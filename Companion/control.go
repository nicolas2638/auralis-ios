package main

import (
 "encoding/base64"
 "encoding/json"
 "fmt"
 "io"
 "net/http"
 "regexp"
 "sync"
 "time"
)

// Only reachable inside the same short-lived, authenticated LAN session as
// the music transfer. No arbitrary strings are interpreted as commands.
type playback struct {
 ID string `json:"id"`
 Title string `json:"title"`
 Artist string `json:"artist"`
 Position float64 `json:"position"`
 Playing bool `json:"playing"`
}
type command struct{
 Cmd string `json:"cmd"`
 ID string `json:"id"`
 Position float64 `json:"position"`
}
type Remote struct {
 mu sync.Mutex
 now playback
 last time.Time
}
var validID=regexp.MustCompile("^[a-f0-9]{64}$")
func (d *Remote) observe(line string){
 b,e:=base64.StdEncoding.DecodeString(line)
 var value playback
 if e!=nil||len(b)>4096||json.Unmarshal(b,&value)!=nil||value.Position<0||value.Position>604800||
   (value.ID!=""&&!validID.MatchString(value.ID)){return}
 d.mu.Lock()
 d.now=value
 d.mu.Unlock()
}
func (d *Remote) read()playback{
 d.mu.Lock()
 defer d.mu.Unlock()
 return d.now
}
func (idx *Index) control(w http.ResponseWriter,r *http.Request){
 d:=&idx.remote
 if r.Method=="GET"{
  w.Header().Set("Content-Type","application/json")
  json.NewEncoder(w).Encode(d.read())
  return
 }
 if r.Method!="POST"{http.Error(w,"Method",405);return}
 var c command
 raw,e:=io.ReadAll(http.MaxBytesReader(w,r.Body,2048))
 if e!=nil||json.Unmarshal(raw,&c)!=nil||c.Position<0||c.Position>604800{
  http.Error(w,"Invalid input",400);return
 }
 switch c.Cmd{
 case "toggle","prev","next":
  c.ID="";c.Position=0
 case "handoff","pause":
  if !validID.MatchString(c.ID){http.Error(w,"Unknown file",400);return}
  if c.Cmd=="handoff"{
   found:=false
   for _,t:=range idx.entries{if t.Hash==c.ID{found=true;break}}
   if !found{http.Error(w,"Not shared",404);return}
  }else if d.read().ID!=c.ID{http.Error(w,"Track changed",409);return}
 default:http.Error(w,"Unknown action",400);return
 }
 d.mu.Lock()
 if time.Since(d.last)<100*time.Millisecond{d.mu.Unlock();http.Error(w,"Busy",429);return}
 d.last=time.Now()
 d.mu.Unlock()
 b,_:=json.Marshal(c)
 idx.send.Lock();fmt.Println("CONTROL "+base64.StdEncoding.EncodeToString(b));idx.send.Unlock()
 // A phone only pauses its own speaker once the target confirms playback.
 if c.Cmd=="handoff"{
  for i:=0;i<50;i++{
   t:=d.read()
   if t.ID==c.ID&&t.Playing&&t.Position>=c.Position-2&&t.Position<=c.Position+6{break}
   select{case <-r.Context().Done():return;case <-time.After(100*time.Millisecond):}
  }
 }
 w.WriteHeader(200)
}
