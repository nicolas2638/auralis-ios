package main
import("encoding/base64";"net";"net/http/httptest";"strings";"testing")
func TestPlaybackControl(t *testing.T){
 _,network,_:=net.ParseCIDR("192.168.3.0/24")
 id:=strings.Repeat("a",64)
 idx:=Index{subnet:network,token:"123",embedded:true,entries:[]Entry{{ID:1,Hash:id}}}
 idx.remote.observe(base64.StdEncoding.EncodeToString([]byte(`{"id":"`+id+`","position":35,"playing":true,"title":"Test"}`)))
 for _,c:=range []struct{method,token,body string;status int}{
  {"GET","","",403},{"GET","123","",200},{"PUT","123","",405},
  {"POST","123",`{"cmd":"launch"}`,400},
  {"POST","123",`{"cmd":"pause","id":"../x"}`,400},
  {"POST","123",`{"cmd":"handoff","id":"`+strings.Repeat("b",64)+`"}`,404},
  {"POST","123",`{"cmd":"handoff","id":"`+id+`","position":35}`,200},
 }{
  r:=httptest.NewRequest(c.method,"/control",strings.NewReader(c.body));r.RemoteAddr="192.168.3.9:8080";r.Header.Set("Authorization","Bearer "+c.token)
  w:=httptest.NewRecorder();idx.ServeHTTP(w,r)
  if w.Code!=c.status{t.Fatalf("expected %d, got %d",c.status,w.Code)}
  if c.method=="GET"&&w.Code==200&&!strings.Contains(w.Body.String(),`"position":35`){t.Fatal("playback offset")}
 }
}
