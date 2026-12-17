using System;
using System.IO;
using System.Text;
using System.Linq;
using System.Collections.Generic;
using System.Security.Cryptography;
using System.Web.Script.Serialization;

internal sealed class TrackInfo
{
    public string id="", file="", title="", artist="", album="", genre="", group="";
    public int year, bpm;
    public double duration;
    public bool favorite, artwork;
    public string[] aliases = new string[0];
}
internal sealed class CacheEntry
{
    public string path;
    public long size, changed;
    public TrackInfo track;
}

internal sealed class MusicIndex
{
    readonly Dictionary<string,string> files = new Dictionary<string,string>();
    internal readonly List<TrackInfo> Tracks = new List<TrackInfo>();
    internal int Skipped;
    static readonly Dictionary<string,string> formats = new Dictionary<string,string>(StringComparer.OrdinalIgnoreCase) {
        {".mp3","audio/mpeg"},{".m4a","audio/mp4"},{".wav","audio/wav"},{".flac","audio/flac"},{".ogg","audio/ogg"}
    };

    internal static string Mime(string path) { return formats[Path.GetExtension(path)]; }
    internal string PathFor(string key)
    {
        string path;
        if (!files.TryGetValue(key,out path) || (File.GetAttributes(path) & FileAttributes.ReparsePoint)!=0) return null;
        return path;
    }
    internal byte[] Cover(string key)
    {
        string path = PathFor(key);
        return path==null ? null : Metadata(path, null);
    }

    internal void Read(string root, IProgress<int> progress)
    {
        if (!Directory.Exists(root)) throw new DirectoryNotFoundException();
        var cachePath = Path.Combine(Program.Home,"index.json");
        var serializer=new JavaScriptSerializer {MaxJsonLength=67108864};
        var cache = new Dictionary<string,CacheEntry>(StringComparer.OrdinalIgnoreCase);
        var updated = new List<CacheEntry>();
        try
        {
            if (File.Exists(cachePath)) foreach (var item in serializer.Deserialize<List<CacheEntry>>(File.ReadAllText(cachePath))) cache[item.path]=item;
        }
        catch (Exception) { cache.Clear(); }
        var dirs = new Stack<string>();
        dirs.Push(root);
        using (var sha=SHA256.Create())
        while (dirs.Count!=0)
        {
            var dir=dirs.Pop();
            FileSystemInfo[] children;
            try { children = new DirectoryInfo(dir).GetFileSystemInfos(); }
            catch (Exception) { if (dir==root) throw; Skipped++; continue; }
            foreach (var item in children)
            {
                try
                {
                    if ((item.Attributes & (FileAttributes.ReparsePoint|FileAttributes.System|FileAttributes.Hidden))!=0) continue;
                    if (item is DirectoryInfo) { dirs.Push(item.FullName); continue; }
                    if (!formats.ContainsKey(item.Extension)) continue;
                    var info=(FileInfo)item;
                    if (info.Length<=0) { Skipped++; continue; }
                    var path=info.FullName;
                    CacheEntry old;
                    TrackInfo t;
                    if (cache.TryGetValue(path,out old) && old.size==info.Length && old.changed==info.LastWriteTimeUtc.Ticks && old.track!=null)
                        t=old.track;
                    else
                    {
                        using (var stream=File.Open(path,FileMode.Open,FileAccess.Read,FileShare.Read))
                        {
                            var id=BitConverter.ToString(sha.ComputeHash(stream)).Replace("-","").ToLowerInvariant();
                            t=new TrackInfo {id=id,file=id};
                        }
                        if (item.Extension.Equals(".mp3",StringComparison.OrdinalIgnoreCase)) Metadata(path,t);
                        var stem=Path.GetFileNameWithoutExtension(path);
                        int split=stem.IndexOf(" - ",StringComparison.Ordinal);
                        if (t.title=="") t.title=(split>0 ? stem.Substring(split+3) : stem).Trim();
                        if (t.artist=="" && split>0) t.artist=stem.Substring(0,split).Trim();
                    }
                    t.group = dir==root ? "" : new DirectoryInfo(dir).Name;
                    updated.Add(new CacheEntry{path=path,size=info.Length,changed=info.LastWriteTimeUtc.Ticks,track=t});
                    if (files.ContainsKey(t.id)) continue;
                    files[t.id]=path;
                    Tracks.Add(t);
                    if (Tracks.Count%50==0) progress.Report(Tracks.Count);
                }
                catch (Exception) { Skipped++; }
            }
        }
        Tracks.Sort((a,b)=>StringComparer.CurrentCultureIgnoreCase.Compare(a.title,b.title));
        Program.Save(cachePath,serializer.Serialize(updated));
    }

    // ID3v2.3/2.4. Ignore unsupported frames, malformed tags and very large images.
    static int Length(byte[] bytes,int start,bool sync)
    {
        int n=0;
        for (int i=0;i<4;i++) n=(n<<(sync?7:8)) | (bytes[start+i] & (sync?127:255));
        return n;
    }

    static byte[] Metadata(string path,TrackInfo track)
    {
        using (var stream=File.Open(path,FileMode.Open,FileAccess.Read,FileShare.Read))
        using (var reader=new BinaryReader(stream))
        {
            var head=reader.ReadBytes(10);
            if (head.Length<10 || head[0]!=73 || head[1]!=68 || head[2]!=51 || (head[3]!=3 && head[3]!=4) || (head[5]&0xC0)!=0) return null;
            long end=Math.Min(stream.Length,10L+Math.Min(Length(head,6,true),16777216));
            while (stream.Position+10<=end)
            {
                byte[] frame=reader.ReadBytes(10);
                var name=Encoding.ASCII.GetString(frame,0,4);
                int len=Length(frame,4,head[3]==4);
                if (len<=0 || stream.Position+len>end) break;
                if (name=="APIC" && len<8388608)
                {
                    var b=reader.ReadBytes(len);
                    int n=Array.IndexOf(b,(byte)0,1);
                    if (n<0 || n>=len-3) continue;
                    n+=2;
                    if (b[0]==1 || b[0]==2)
                    {
                        while (n+1<len && (b[n]!=0 || b[n+1]!=0)) n+=2;
                        n+=2;
                    }
                    else { while (n<len && b[n++]!=0) {} }
                    if (n+8>=len || !((b[n]==255 && b[n+1]==216) || (b[n]==137 && b[n+1]==80 && b[n+2]==78 && b[n+3]==71))) continue;
                    if (track==null) return b.Skip(n).ToArray();
                    track.artwork=true;
                }
                else if (track!=null && name.StartsWith("T") && len<=8192)
                {
                    var b=reader.ReadBytes(len);
                    var encoding=b[0]==3?Encoding.UTF8:b[0]==2 || (b[0]==1 && len>2 && b[1]==254)?Encoding.BigEndianUnicode:b[0]==1?Encoding.Unicode:Encoding.GetEncoding(28591);
                    string value=encoding.GetString(b,1,len-1).Trim('\0','\uFEFF',' ','\r','\n').Split('\0')[0];
                    if (value.Length>400) value=value.Substring(0,400);
                    int v;
                    switch (name)
                    {
                        case "TIT2": track.title=value; break;
                        case "TPE1": track.artist=value; break;
                        case "TALB": track.album=value; break;
                        case "TCON": track.genre=value; break;
                        case "TYER": case "TDRC": if (value.Length>=4 && int.TryParse(value.Substring(0,4),out v)) track.year=v; break;
                        case "TBPM": if (int.TryParse(value,out v) && v>0) track.bpm=v; break;
                        case "TLEN": if (int.TryParse(value,out v) && v>0) track.duration=v/1000.0; break;
                    }
                }
                else stream.Seek(len,SeekOrigin.Current);
            }
        }
        return null;
    }

    internal static string Fixture(string home)
    {
        var dir=Directory.CreateDirectory(Path.Combine(home,"Audio")).FullName;
        using (var writer=new BinaryWriter(File.Create(Path.Combine(dir,"Auralis - Piano calme.wav"))))
        {
            writer.Write(Encoding.ASCII.GetBytes("RIFF"));
            writer.Write(32036);
            writer.Write(Encoding.ASCII.GetBytes("WAVEfmt "));
            writer.Write(16); writer.Write((short)1); writer.Write((short)1);
            writer.Write(8000); writer.Write(16000); writer.Write((short)2); writer.Write((short)16);
            writer.Write(Encoding.ASCII.GetBytes("data")); writer.Write(32000);
            for (int i=0; i<16000; i++) writer.Write((short)(500*Math.Sin(i*2*Math.PI*440/8000)));
        }
        // Fifty silent MPEG-1 Layer III frames with a small ID3v2.3 title tag.
        using (var w=new BinaryWriter(File.Create(Path.Combine(dir,"Auralis - Test.mp3"))))
        {
            var title=Encoding.UTF8.GetBytes("Été en Italie");
            w.Write(new byte[]{73,68,51,3,0,0,0,0,0,(byte)(11+title.Length)});
            w.Write(Encoding.ASCII.GetBytes("TIT2"));
            w.Write(new byte[]{0,0,0,(byte)(title.Length+1),0,0,3});
            w.Write(title);
            for (int i=0;i<50;i++)
            {
                w.Write(new byte[]{255,251,144,192});
                w.Write(new byte[413]);
            }
        }
        return dir;
    }
}
