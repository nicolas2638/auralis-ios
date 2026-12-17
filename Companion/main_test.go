package main
import("os";"strings";"net";"net/http/httptest";"testing";"path/filepath")
func TestTransfer(t *testing.T){
 dir:=t.TempDir();os.Mkdir(filepath.Join(dir,"album"),0700)
 os.WriteFile(filepath.Join(dir,"album","a.mp3"),[]byte("audio"),0600)
 os.WriteFile(filepath.Join(dir,"notes.txt"),[]byte("private"),0600)
 os.Symlink(filepath.Join(dir,"notes.txt"),filepath.Join(dir,"alias.mp3"))
 root,_:=os.OpenRoot(dir);defer root.Close()
 _,subnet,_:=net.ParseCIDR("192.168.1.0/24")
 idx:=Index{root:root,subnet:subnet,token:"123"}
 if idx.scan()!=nil||len(idx.paths)!=1||idx.entries[0].Group!="album"{t.Fatal(idx.paths)}
 for _,c:=range []struct{path,token,host,method string;code int}{
 {"/list","","192.168.1.2","GET",403},{"/file/0","123","192.168.1.2","GET",200},{"/list","123","192.168.1.2","GET",200},
 {"/file/1","123","192.168.1.2","GET",404},{"/file/../../notes.txt","123","192.168.1.2","GET",404},{"/file/0","123","192.168.1.2","DELETE",405},{"/list","123","192.168.2.4","GET",403}}{
 r:=httptest.NewRequest(c.method,c.path,nil);r.RemoteAddr=c.host+":9000";r.Header.Set("Authorization","Bearer "+c.token)
 w:=httptest.NewRecorder();idx.ServeHTTP(w,r)
 if w.Code!=c.code{t.Fatal(c,w.Code)}
 }
}
func TestExports(t *testing.T){
 dir:=t.TempDir()
 os.WriteFile(filepath.Join(dir,"state.json"),[]byte("{\"tracks\":[]}"),0600)
 os.WriteFile(filepath.Join(dir,"custom-playlists.json"),[]byte("<html>sign in</html>"),0600)
 os.WriteFile(filepath.Join(dir,"other.json"),[]byte("{\"tracks\":[]}"),0600)
 exports:=readExports(dir)
 if len(exports)!=1 || exports["state.json"]==nil{t.Fatal("Expected a single JSON library")}
 _,subnet,_:=net.ParseCIDR("192.168.1.0/24")
 idx:=Index{exports:exports,subnet:subnet,token:"123"}
 for _,p:=range []string{"/exports","/exports/state.json","/exports/other.json","/exports/../state.json"}{
  r:=httptest.NewRequest("GET",p,nil);r.RemoteAddr="192.168.1.2:9000";r.Header.Set("Authorization","Bearer 123")
  w:=httptest.NewRecorder();idx.ServeHTTP(w,r)
  want:=200;if p!="/exports"&&p!="/exports/state.json"{want=404}
  if w.Code!=want{t.Fatal(p,w.Code)}
 }
}
func TestMobileMerge(t *testing.T){
 _,subnet,_:=net.ParseCIDR("192.168.1.0/24")
 idx:=Index{subnet:subnet,token:"123",embedded:true}
 for _,c:=range []struct{body,token string; want int}{
  {"invalid","123",400},{"{}","123",400},
  {"{\"playlists\":[],\"tracks\":[]}","wrong",403},
  {"{\"playlists\":[],\"tracks\":[]}","123",200},
 }{
  r:=httptest.NewRequest("POST","/share",strings.NewReader(c.body))
  r.RemoteAddr="192.168.1.2:9000";r.Header.Set("Authorization","Bearer "+c.token)
  w:=httptest.NewRecorder();idx.ServeHTTP(w,r)
  if w.Code!=c.want{t.Fatal(w.Code,c.want)}
 }
}
