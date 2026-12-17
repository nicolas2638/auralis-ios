using System;
using System.IO;
using System.Text;
using System.Linq;
using System.Net;
using System.Diagnostics;
using System.Threading.Tasks;
using System.Windows.Forms;
using System.Web.Script.Serialization;

internal sealed partial class PlayerWindow
{
    Process sharing;
    bool inbox;
    void StopSharing()
    {
        var old = sharing;
        sharing=null;
        if(old!=null)
        {
            try{old.StandardInput.Close();}catch{}
            try{if(!old.WaitForExit(550))old.Kill();}catch{}
            old.Dispose();
        }
        if(!IsDisposed) Tell(new {type="sharing",qr=""});
    }

    async Task Share(string snapshot,bool useModel)
    {
        if(scanning || !Directory.Exists(folder) || snapshot==null || Program.Utf8.GetByteCount(snapshot)>32000000)
        {
            Tell(new{type="notice",text="Choisis ton dossier de musique et attends la fin de l’analyse."});
            return;
        }
        var detail=useModel?"\nLes appareils associés pourront aussi demander des suggestions au modèle Qwen sur ce PC.":"";
        if(MessageBox.Show(this,"Les appareils qui scannent le QR pourront copier la musique de ce dossier et de ses sous-dossiers, tes playlists et tes favoris, voir le titre local en cours et piloter le lecteur pendant une heure.\n\n"+folder+detail+"\n\nActiver le partage sur ce réseau privé ?","Auralis · Wi-Fi",MessageBoxButtons.YesNo,MessageBoxIcon.Question)!=DialogResult.Yes)return;
        StopSharing();
        var exe=Path.Combine(Program.Home,"WiFi-"+Guid.NewGuid().ToString("N")+".exe");
        var data=Program.Bytes("AuralisShare.exe");
        using(var file=new FileStream(exe,FileMode.CreateNew,FileAccess.Write,FileShare.None))file.Write(data,0,data.Length);
        var proc=new Process {StartInfo=new ProcessStartInfo {
            FileName=exe,Arguments="\""+folder.TrimEnd('\\')+"\" "+(useModel?"--ollama":"--local")+" --desktop",
            CreateNoWindow=true,UseShellExecute=false,RedirectStandardInput=true,RedirectStandardOutput=true,
            StandardOutputEncoding=Program.Utf8,WorkingDirectory=Program.Home
        }};
        sharing=proc;
        try
        {
            proc.Start();
            Tell(new{type="sharing",qr="waiting"});
            await proc.StandardInput.WriteLineAsync(Convert.ToBase64String(Program.Utf8.GetBytes(snapshot)));
            await proc.StandardInput.FlushAsync();
            while(sharing==proc && !IsDisposed)
            {
                string line=await proc.StandardOutput.ReadLineAsync();
                if(line==null||sharing!=proc||IsDisposed)break;
                if(line.StartsWith("PAIR ") && line.Length<500000)
                    Tell(new{type="sharing",qr=line.Substring(5)});
                if(line.StartsWith("CONTROL ")&&line.Length<4096)
                    Tell(new{type="remote",data=Program.Utf8.GetString(Convert.FromBase64String(line.Substring(8)))});
                if(line.StartsWith("IMPORT ")&&line.Length<24000000 && !inbox)
                {
                    inbox=true;
                    try{
                        var candidate=Program.Utf8.GetString(Convert.FromBase64String(line.Substring(7)));
                        if(MessageBox.Show(this,"Un appareil associé propose des playlists et favoris. Les fusionner avec ta bibliothèque ?","Auralis · Demande reçue",MessageBoxButtons.YesNo,MessageBoxIcon.Question)==DialogResult.Yes)
                            Tell(new{type="sharedLists",data=candidate});
                    }finally{inbox=false;}
                }
            }
        }
        catch(Exception){ }
        finally
        {
            if(sharing==proc&&!IsDisposed)
            {
                StopSharing();
                Tell(new{type="notice",text="Partage terminé. Vérifie le réseau privé et relance-le si besoin."});
            }
            try{File.Delete(exe);}catch{}
        }
    }

    static string Hints(string request)
    {
        if(string.IsNullOrWhiteSpace(request)||request.Length>350)return "";
        var codec=new JavaScriptSerializer();
        var payload=codec.Serialize(new {
            model="qwen3:8b",think=false,stream=false,options=new{num_predict=90},
            messages=new[]{
                new{role="system",content="Convert this French or Italian music request to 15 comma-separated relevant artist names, genres and mood tags. Respect exclusions. No explanations."},
                new{role="user",content=request}
            }
        });
        var q=(HttpWebRequest)WebRequest.Create("http://127.0.0.1:11434/api/chat");
        q.AllowAutoRedirect=false;q.Proxy=null;q.Timeout=55000;q.ReadWriteTimeout=55000;
        q.Method="POST";q.ContentType="application/json";
        var data=Program.Utf8.GetBytes(payload);
        using(var s=q.GetRequestStream())s.Write(data,0,data.Length);
        using(var res=(HttpWebResponse)q.GetResponse())
        using(var reader=new StreamReader(res.GetResponseStream()))
        {
            if(res.StatusCode!=HttpStatusCode.OK)return "";
            var buf=new char[65536];int n=reader.ReadBlock(buf,0,buf.Length);
            var map=codec.DeserializeObject(new string(buf,0,n)) as System.Collections.Generic.Dictionary<string,object>;
            var msg=map["message"] as System.Collections.Generic.Dictionary<string,object>;
            return (string)msg["content"];
        }
    }
}
