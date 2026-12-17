package main

import (
 "bytes"
 "bufio"
 "encoding/base64"
 "sync"
 "crypto/ecdsa"
 "crypto/elliptic"
 "crypto/rand"
 "crypto/sha256"
 "crypto/subtle"
 "crypto/tls"
 "crypto/x509"
 "encoding/hex"
 "encoding/json"
 "fmt"
 "io"
 "io/fs"
 "math/big"
 "net"
 "net/http"
 "os"
 "os/exec"
 "path/filepath"
 "strconv"
 "strings"
 "time"

 qr "github.com/skip2/go-qrcode"
)

type Entry struct { ID int; Name string; Group string; Size int64; Hash string }
type Index struct {exports map[string][]byte;root *os.Root; paths []string; entries []Entry; token string; subnet *net.IPNet; ai bool; embedded bool; send sync.Mutex; remote Remote}
// Only two explicit JSON exports beside the launcher are eligible. No filesystem paths from the phone.
func readExports(dir string) map[string][]byte{
 exports:=make(map[string][]byte)
 for _,name:=range []string{"state.json","custom-playlists.json"}{
    path:=filepath.Join(dir,name)
    st,err:=os.Lstat(path)
    if err!=nil||!st.Mode().IsRegular()||st.Size()>32*1024*1024{continue}
    data,err:=os.ReadFile(path);if err!=nil{continue}
    data=bytes.TrimPrefix(data,[]byte{0xef,0xbb,0xbf})
    var shape struct{Tracks []json.RawMessage;Playlists []json.RawMessage}
    if json.Unmarshal(data,&shape)!=nil||shape.Tracks==nil&&shape.Playlists==nil{continue}
    exports[name]=data
 }
 return exports
}
func (idx *Index)scan()error{
 return fs.WalkDir(idx.root.FS(),".",func(path string,d fs.DirEntry,err error)error{
  if err!=nil {if path=="."{return err};return nil}
  if path=="."{return nil}
  if strings.HasPrefix(d.Name(),".")||d.Type()&os.ModeSymlink!=0 {if d.IsDir(){return fs.SkipDir};return nil}
  if d.IsDir(){return nil}
  switch strings.ToLower(filepath.Ext(path)){
  case ".mp3",".m4a",".wav",".aac",".caf",".aiff",".flac",".aif":
  default:return nil
  }
  info,e:=d.Info(); if e!=nil||!info.Mode().IsRegular()||info.Size()<1{return nil}
  f,e:=idx.root.Open(path);if e!=nil{return nil}
  h:=sha256.New();_,e=io.Copy(h,f);f.Close();if e!=nil{return nil}
  group:=filepath.ToSlash(filepath.Dir(path));if group=="."{group=""}
  idx.entries=append(idx.entries,Entry{len(idx.paths),d.Name(),group,info.Size(),hex.EncodeToString(h.Sum(nil))})
  idx.paths=append(idx.paths,path)
  if len(idx.paths)%100==0{fmt.Printf("%d morceaux analyses...\n",len(idx.paths))}
  return nil
 })
}
func (idx *Index)ServeHTTP(w http.ResponseWriter,r *http.Request){
 host,_,_:=net.SplitHostPort(r.RemoteAddr)
 if !idx.subnet.Contains(net.ParseIP(host)) || subtle.ConstantTimeCompare([]byte(r.Header.Get("Authorization")),[]byte("Bearer "+idx.token))!=1 {http.Error(w,"Acces refuse",403);return}
 w.Header().Set("Cache-Control","no-store")
 if idx.embedded && r.URL.Path=="/control"{idx.control(w,r);return}
 if r.Method=="POST"&&r.URL.Path=="/share"&&idx.embedded{
  data,err:=io.ReadAll(http.MaxBytesReader(w,r.Body,16*1024*1024))
  var shape struct{Tracks []json.RawMessage; Playlists []json.RawMessage}
  if err!=nil || json.Unmarshal(data,&shape)!=nil || shape.Tracks==nil || shape.Playlists==nil {http.Error(w,"Invalid collection",400);return}
  idx.send.Lock();defer idx.send.Unlock()
  fmt.Println("IMPORT "+base64.StdEncoding.EncodeToString(data))
  w.WriteHeader(200);return
 }
 if r.Method=="POST"&&r.URL.Path=="/mix"&&idx.ai{assistant(w,r);return}
 if r.Method!="GET"{http.Error(w,"Lecture seule",405);return}
 if r.URL.Path=="/exports"{
  names:=[]string{};for _,name:=range []string{"state.json","custom-playlists.json"}{if _,ok:=idx.exports[name];ok{names=append(names,name)}}
  w.Header().Set("Content-Type","application/json");json.NewEncoder(w).Encode(names);return
 }
 if data,ok:=idx.exports[strings.TrimPrefix(r.URL.Path,"/exports/")];ok&&strings.HasPrefix(r.URL.Path,"/exports/"){
  w.Header().Set("Content-Type","application/json");w.Write(data);return
 }
 if r.URL.Path=="/list"{w.Header().Set("Content-Type","application/json");json.NewEncoder(w).Encode(idx.entries);return}
 if strings.HasPrefix(r.URL.Path,"/file/"){
  n,err:=strconv.Atoi(strings.TrimPrefix(r.URL.Path,"/file/"))
  if err==nil&&n>=0&&n<len(idx.paths){
   file,e:=idx.root.Open(idx.paths[n]);if e!=nil{http.NotFound(w,r);return};defer file.Close()
   st,e:=file.Stat();if e!=nil||!st.Mode().IsRegular(){http.NotFound(w,r);return}
   w.Header().Set("Content-Type","application/octet-stream");http.ServeContent(w,r,idx.entries[n].Name,st.ModTime(),file);return
  }
 }
 http.NotFound(w,r)
}
func assistant(w http.ResponseWriter,r *http.Request){
 q,err:=io.ReadAll(io.LimitReader(r.Body,2049));if err!=nil||len(q)>2048||len(q)==0{http.Error(w,"Demande invalide",400);return}
 data,_:=json.Marshal(map[string]any{"model":"qwen3:8b","think":false,"stream":false,"options":map[string]any{"num_predict":90},"messages":[]map[string]string{
  {"role":"system","content":"Turn this French or Italian music request into a list of 15 relevant artist names, genres and mood tags for a local search. Only comma separated search terms, no explanations. Respect exclusions."},{"role":"user","content":string(q)},
 }})
 req,_:=http.NewRequestWithContext(r.Context(),"POST","http://127.0.0.1:11434/api/chat",bytes.NewReader(data))
 req.Header.Set("Content-Type","application/json")
 client:=http.Client{Timeout:55*time.Second,CheckRedirect:func(*http.Request,[]*http.Request)error{return http.ErrUseLastResponse}}
 res,err:=client.Do(req);if err!=nil{http.Error(w,"Ollama indisponible",503);return}
 defer res.Body.Close()
 var reply struct{Message struct{Content string}}
 if res.StatusCode!=200||json.NewDecoder(io.LimitReader(res.Body,65536)).Decode(&reply)!=nil||reply.Message.Content==""{http.Error(w,"Modele indisponible",503);return}
 w.Header().Set("Content-Type","text/plain; charset=utf-8");io.WriteString(w,reply.Message.Content)
}
func address()(*net.IPNet,error){
 all,err:=net.InterfaceAddrs();if err!=nil{return nil,err}
 var best *net.IPNet
 for _,a:=range all {ip,ok:=a.(*net.IPNet);if !ok||ip.IP.To4()==nil||!ip.IP.IsPrivate(){continue}
 if best==nil||ip.IP.To4()[0]==192 {best=ip} }
 if best==nil{return nil,fmt.Errorf("connecte ton PC au reseau local")}
 // Prefer the active LAN route. This opens a UDP socket without sending a packet.
 if conn,e:=net.Dial("udp4","192.0.2.1:9");e==nil{defer conn.Close();local:=conn.LocalAddr().(*net.UDPAddr).IP
 for _,a:=range all{if ip,ok:=a.(*net.IPNet);ok&&ip.IP.IsPrivate()&&ip.IP.Equal(local){return ip,nil}}}
 return best,nil
}
func run()error{
 if len(os.Args)<2{return fmt.Errorf("glisse ton dossier de musique sur Auralis-PC.exe")}
 dir,err:=filepath.Abs(os.Args[1]);if err!=nil{return err}
 if filepath.Dir(dir)==dir{return fmt.Errorf("choisis un dossier de musique")}
 root,err:=os.OpenRoot(dir);if err!=nil{return err};defer root.Close()
 subnet,err:=address();if err!=nil{return err}
 key,err:=ecdsa.GenerateKey(elliptic.P256(),rand.Reader);if err!=nil{return err}
 cert:=&x509.Certificate{SerialNumber:big.NewInt(1),NotBefore:time.Now().Add(-time.Hour),NotAfter:time.Now().Add(24*time.Hour),IPAddresses:[]net.IP{subnet.IP},KeyUsage:x509.KeyUsageDigitalSignature,ExtKeyUsage:[]x509.ExtKeyUsage{x509.ExtKeyUsageServerAuth}}
 der,err:=x509.CreateCertificate(rand.Reader,cert,cert,&key.PublicKey,key);if err!=nil{return err}
 token:=make([]byte,32);rand.Read(token)
 embedded:=len(os.Args)>3&&os.Args[3]=="--desktop"
 idx:=&Index{root:root,embedded:embedded,token:hex.EncodeToString(token),subnet:subnet,ai:len(os.Args)>2&&os.Args[2]=="--ollama",entries:[]Entry{}}
 input:=bufio.NewReader(os.Stdin)
 if embedded{
  line,e:=input.ReadString('\n')
  if e!=nil{return e}
  raw,e:=base64.StdEncoding.DecodeString(strings.TrimSpace(line))
  if e!=nil || !json.Valid(raw) || len(raw)>32*1024*1024{return fmt.Errorf("invalid snapshot")}
  idx.exports=map[string][]byte{"state.json":raw}
 }
 fmt.Println("AURALIS    /    Lecture seule\nDossier :",dir,"\nPreparation de la liste...")
 if err=idx.scan();err!=nil{return err}
 if len(os.Args)>3&&os.Args[3]=="--exports"{
  if exe,e:=os.Executable();e==nil{idx.exports=readExports(filepath.Dir(exe))}
  fmt.Printf("%d export(s) JSON disponible(s) dans Auralis.\n",len(idx.exports))
 }
 if len(idx.paths)==0&&len(idx.exports)==0{return fmt.Errorf("aucun fichier musical trouve")}
 listener,err:=tls.Listen("tcp4",subnet.IP.String()+":0",&tls.Config{MinVersion:tls.VersionTLS12,Certificates:[]tls.Certificate{{Certificate:[][]byte{der},PrivateKey:key}}});if err!=nil{return err}
 defer listener.Close()
 code:=fmt.Sprintf("auralis://pair?host=%s&pin=%x&token=%s",listener.Addr(),sha256.Sum256(der),idx.token)
 if embedded{
  png,e:=qr.Encode(code,qr.Medium,620)
  if e!=nil{return e}
  fmt.Println("PAIR "+base64.StdEncoding.EncodeToString(png))
 }else{
 file,err:=os.CreateTemp("","Auralis-*.png");if err!=nil{return err}
 file.Close();defer os.Remove(file.Name())
 if err=qr.WriteFile(code,qr.Medium,620,file.Name());err!=nil{return err}
 fmt.Printf("\n%d titres  |  %s\nSur ton iPhone : Bibliotheque > Depuis mon PC.\nScanne le QR code. Garde-le prive.\n",len(idx.paths),listener.Addr())
 if idx.ai{fmt.Println("Ollama local disponible si qwen3:8b est installe.")}
 if err=exec.Command("rundll32.exe","url.dll,FileProtocolHandler",file.Name()).Start();err!=nil{fmt.Println("QR :",file.Name())}
 fmt.Println("Appuie sur Entree pour fermer le partage.")
 }
 server:=http.Server{Handler:idx,ReadHeaderTimeout:6*time.Second,ReadTimeout:20*time.Second,WriteTimeout:5*time.Minute,IdleTimeout:30*time.Second,MaxHeaderBytes:8192}
 go func(){
  defer server.Close()
  if !embedded {fmt.Scanln();return}
  lines:=bufio.NewScanner(input)
  for lines.Scan(){idx.remote.observe(lines.Text())}
 }()
 if embedded{time.AfterFunc(time.Hour,func(){server.Close()})}
 if err=server.Serve(listener);err!=http.ErrServerClosed{return err}
 return nil
}
func main(){if err:=run();err!=nil{if len(os.Args)>3&&os.Args[3]=="--desktop"{fmt.Println("ERROR");return};fmt.Println("Auralis :",err,"\nAppuie sur Entree pour fermer.");fmt.Scanln()}}
