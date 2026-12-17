// .NET Framework 4.8, x64. Use immutable side-by-side versions. No recursive
// deletion of the install root, and no extraction into an existing directory.
using System;
using System.IO;
using System.IO.Compression;
using System.Diagnostics;
using System.Linq;
using System.Collections.Generic;
using System.Security.Cryptography;
using System.Text.RegularExpressions;
using System.Threading;
using System.Web.Script.Serialization;
using System.Windows.Forms;
using Microsoft.Win32;

class NotesSetup {
    const string Asset = "Notes-Windows-x64-portable.zip";
    const string Uninstall = @"Software\Microsoft\Windows\CurrentVersion\Uninstall\LumaNotes";
    static readonly string Root = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"Programs","Luma Notes");
    static readonly string Here = AppDomain.CurrentDomain.BaseDirectory.TrimEnd('\\');
    static readonly JavaScriptSerializer Json = new JavaScriptSerializer();
    static readonly string[] Required = {"notes.exe","NotesSetup.exe","flutter_windows.dll","data/icudtl.dat","data/app.so","icons/notes_0.ico","LICENSE-SABER.txt","release-evidence/windows-file-manifest.json","vcruntime140.dll","msvcp140.dll"};
    static void Require(bool ok) { if (!ok) throw new InvalidDataException(); }
    static string Hash(Stream s) {
        using (var sha=SHA256.Create()) return BitConverter.ToString(sha.ComputeHash(s)).Replace("-","").ToLowerInvariant();
    }
    internal static string Digest(string path) { using(var f=File.OpenRead(path)) return Hash(f); }
    static void NoLinks(string path) {
        for(var d=new DirectoryInfo(path); d!=null; d=d.Parent)
            if(d.Exists) Require((d.Attributes & FileAttributes.ReparsePoint)==0);
    }
    internal static string Safe(string dir,string name) {
        Require(!String.IsNullOrEmpty(name) && name.Length<230);
        foreach(var part in name.Replace('\\','/').Split('/')) {
            Require(part.Length>0 && part.TrimEnd(' ','.')==part && part.IndexOfAny(Path.GetInvalidFileNameChars())<0);
            Require(!Regex.IsMatch(part,@"^(con|prn|aux|nul|clock\$|conin\$|conout\$|com[0-9¹²³]|lpt[0-9¹²³]) *(\.|$)",RegexOptions.IgnoreCase));
        }
        string path=Path.GetFullPath(Path.Combine(dir,name));
        Require(path.StartsWith(dir+"\\",StringComparison.OrdinalIgnoreCase));
        NoLinks(Path.GetDirectoryName(path));
        if(File.Exists(path)||Directory.Exists(path))
            Require((File.GetAttributes(path)&FileAttributes.ReparsePoint)==0);
        return path;
    }
    internal static void Authenticate(byte[] data, byte[] sig, string pin) {
        using(var rsa=new RSACryptoServiceProvider(new CspParameters(24))) {
            rsa.PersistKeyInCsp=false;
            rsa.FromXmlString(pin);
            Require(rsa.PublicOnly && rsa.KeySize>=3072 && rsa.VerifyData(data,"SHA256",sig));
        }
    }
    static Dictionary<string,object> Verify(string dir) {
        var data=File.ReadAllBytes(Path.Combine(dir,"release.json"));
        var sig=File.ReadAllBytes(Path.Combine(dir,"release.sig"));
        Require(data.Length<=32768 && sig.Length<=1024);
        using(var reader=new StreamReader(typeof(NotesSetup).Assembly.GetManifestResourceStream("publisher.xml")))
            Authenticate(data,sig,reader.ReadToEnd());
        var m=Json.Deserialize<Dictionary<string,object>>(System.Text.Encoding.UTF8.GetString(data));
        var current=FileVersionInfo.GetVersionInfo(Path.Combine(Here,"notes.exe"));
        Require((int)m["schema"]==1 && (string)m["repo"]=="jared-dot/Luma-Notes" &&
            (string)m["asset"]==Asset && (string)m["product"]=="com.luna.notes" &&
            (string)m["platform"]=="windows-x64" && (string)m["publisher"]=="Luma Notes" &&
            (string)m["trust"]=="rsa-sha256-v1" && (string)m["tag"]=="v"+m["version"] &&
            (int)m["code"]>current.FilePrivatePart &&
            new Version((string)m["version"])>new Version(current.FileMajorPart,current.FileMinorPart,current.FileBuildPart));
        return m;
    }
    internal static void Extract(string dir,string stage,Dictionary<string,object> m) {
        using(var file=File.OpenRead(Path.Combine(dir,Asset))) {
            Require(file.Length==(int)m["size"] && file.Length<=536870912 && Hash(file)==(string)m["sha256"]);
            file.Position=0;
            using(var zip=new ZipArchive(file,ZipArchiveMode.Read)) {
                var seen=new HashSet<string>(StringComparer.OrdinalIgnoreCase);
                long total=0;
                Require(zip.Entries.Count<=12000);
                foreach(var e in zip.Entries) {
                    var type=(e.ExternalAttributes>>16)&0xf000;
                    Require((type==0||type==0x8000||type==0x4000) && (e.ExternalAttributes&1024)==0);
                    var path=Safe(stage,e.FullName.TrimEnd('/','\\'));
                    Require(seen.Add(path) && e.Length<=268435456 && (total+=e.Length)<=1073741824 &&
                            e.Length<=Math.Max(1048576,500*e.CompressedLength));
                }
                foreach(var e in zip.Entries) {
                    if(e.Name.Length==0) continue;
                    var path=Safe(stage,e.FullName);
                    Directory.CreateDirectory(Path.GetDirectoryName(path));
                    using(var src=e.Open())
                    using(var dst=new FileStream(path,FileMode.CreateNew,FileAccess.Write)) {
                        var buf=new byte[65536]; int read;
                        while((read=src.Read(buf,0,buf.Length))>0) {
                            Require(dst.Length+read<=e.Length);
                            dst.Write(buf,0,read);
                        }
                        Require(dst.Length==e.Length);
                    }
                }
            }
        }
        var info=FileVersionInfo.GetVersionInfo(Path.Combine(stage,"notes.exe"));
        Require(info.FilePrivatePart==(int)m["code"] && info.ProductVersion.Split('+')[0]==(string)m["version"]);
    }
    static IEnumerable<string> Files(string path) {
        NoLinks(path);
        foreach(var f in Directory.GetFiles(path)) {
            Require((File.GetAttributes(f)&FileAttributes.ReparsePoint)==0);
            yield return f;
        }
        foreach(var d in Directory.GetDirectories(path))
            foreach(var f in Files(d)) yield return f;
    }
    static string Shortcut(bool desktop) {
        return Path.Combine(Environment.GetFolderPath(desktop?Environment.SpecialFolder.DesktopDirectory:Environment.SpecialFolder.Programs),"Luma Notes.lnk");
    }
    static void Link(string dir,bool desktop,bool remove) {
        string path=Shortcut(desktop);
        dynamic shell=Activator.CreateInstance(Type.GetTypeFromProgID("WScript.Shell"));
        dynamic link=shell.CreateShortcut(path);
        if(File.Exists(path) && !String.Equals((string)link.TargetPath,Path.Combine(dir,"notes.exe"),StringComparison.OrdinalIgnoreCase)
            && !String.Equals((string)link.TargetPath,Path.Combine(Active(),"notes.exe"),StringComparison.OrdinalIgnoreCase))return;
        if(remove){if(File.Exists(path))File.Delete(path);return;}
        link.TargetPath=Path.Combine(dir,"notes.exe");
        link.WorkingDirectory=dir;
        link.IconLocation=Path.Combine(dir,"icons","notes_0.ico");
        link.Save();
    }
    static string Active(){
        return (string)Registry.GetValue(@"HKEY_CURRENT_USER\"+Uninstall,"InstallLocation","")??"";
    }
    static void Register(string dir,bool desktop) {
        Link(dir,false,false);
        if(desktop)Link(dir,true,false);
        using(var key=Registry.CurrentUser.CreateSubKey(Uninstall)){
            key.SetValue("DisplayName","Luma Notes");
            key.SetValue("DisplayIcon",Path.Combine(dir,"icons","notes_0.ico"));
            key.SetValue("DisplayVersion",FileVersionInfo.GetVersionInfo(Path.Combine(dir,"notes.exe")).ProductVersion);
            key.SetValue("UninstallString","\""+Path.Combine(dir,"NotesSetup.exe")+"\" uninstall");
            key.SetValue("InstallLocation",dir);
            key.SetValue("DesktopShortcut",desktop?1:0);
            key.Flush();
        }
    }
    static void Remove(){
        Require(Active()==Here && Path.GetDirectoryName(Here)==Root);
        if(MessageBox.Show("Remove managed Notes program files? Your library will be kept.","Notes",MessageBoxButtons.YesNo)!=DialogResult.Yes)return;
        Link(Here,false,true);Link(Here,true,true);
        foreach(var dir in Directory.GetDirectories(Root,"Notes-*")) {
            NoLinks(dir);
            if(!Regex.IsMatch(Path.GetFileName(dir),@"^Notes-[0-9a-f]{32}$"))continue;
            var ledger=Safe(dir,".owned.json");
            if(!File.Exists(ledger))continue;
            var owned=Json.Deserialize<Dictionary<string,string>>(File.ReadAllText(ledger));
            foreach(var item in owned) {
                var path=Safe(dir,item.Key);
                if(File.Exists(path)&&Digest(path)==item.Value) {
                    if(path==Application.ExecutablePath) File.Move(path,Path.Combine(Path.GetTempPath(),Guid.NewGuid()+".old"));
                    else File.Delete(path);
                }
            }
            File.Delete(ledger);
            var journal=Safe(dir,".transaction");
            if(File.Exists(journal))File.Delete(journal);
            foreach(var empty in owned.Keys.Select(k=>Path.GetDirectoryName(Safe(dir,k))).Distinct().Where(d=>d!=dir&&Directory.Exists(d)).OrderByDescending(d=>d.Length)){
                NoLinks(empty);
                if(!Directory.EnumerateFileSystemEntries(empty).Any())Directory.Delete(empty);
            }
            if(!Directory.EnumerateFileSystemEntries(dir).Any())Directory.Delete(dir);
        }
        Registry.CurrentUser.DeleteSubKey(Uninstall);
    }
    static void Journal(string dir,string state) {
        var path=Path.Combine(dir,".transaction");
        using(var f=new FileStream(path,FileMode.Create,FileAccess.Write)) {
            var bytes=System.Text.Encoding.UTF8.GetBytes(state);
            f.Write(bytes,0,bytes.Length);f.Flush(true);
        }
    }
    static int Install(string[] args) {
        bool update=args.Length==3 && args[0]=="update";
        Require(update||args.Length==0);
        NoLinks(Root);
        if(Directory.Exists(Root)&&Directory.EnumerateFileSystemEntries(Root).Any()){
            Require(File.Exists(Path.Combine(Root,".notes-root")));
        } else {
            Directory.CreateDirectory(Root);
            using(File.Open(Path.Combine(Root,".notes-root"),FileMode.CreateNew)){}
        }
        if(!update && MessageBox.Show("Install Notes for this user?","Notes",MessageBoxButtons.YesNo)!=DialogResult.Yes)return 0;
        var stage=Path.Combine(Root,"Notes-"+Guid.NewGuid().ToString("N"));
        Require(!Directory.Exists(stage));
        if(update){
            var m=Verify(args[1]);
            Directory.CreateDirectory(stage);
            Extract(args[1],stage,m);
        } else {
            Require(!Root.StartsWith(Here+"\\",StringComparison.OrdinalIgnoreCase));
            // The portable folder may also contain user documents. Copy
            // only the build inventory and its release evidence.
            var evidence=Path.Combine(Here,"release-evidence");
            var inventory=Json.Deserialize<Dictionary<string,object>>(File.ReadAllText(Path.Combine(evidence,"windows-file-manifest.json")));
            var files=Files(evidence).ToList();
            foreach(Dictionary<string,object> item in (object[])inventory["files"]){
                var path=Safe(Here,(string)item["path"]);
                Require(Digest(path)==(string)item["sha256"]);
                files.Add(path);
            }
            Directory.CreateDirectory(stage);
            foreach(var f in files) {
                var path=Safe(stage,f.Substring(Here.Length+1));
                Directory.CreateDirectory(Path.GetDirectoryName(path));
                File.Copy(f,path);
            }
        }
        foreach(var name in Required)Require(File.Exists(Safe(stage,name)));
        Require(Directory.Exists(Path.Combine(stage,"data","flutter_assets")));
        var old=Active();
        if(old!=""){
            Require(Path.GetDirectoryName(old)==Root && File.Exists(Path.Combine(old,".owned.json")));
            Require(FileVersionInfo.GetVersionInfo(Path.Combine(stage,"notes.exe")).FilePrivatePart>
                    FileVersionInfo.GetVersionInfo(Path.Combine(old,"notes.exe")).FilePrivatePart);
        }
        var hashes=Files(stage).ToDictionary(p=>p.Substring(stage.Length+1),Digest);
        File.WriteAllText(Path.Combine(stage,".owned.json"),Json.Serialize(hashes));
        bool desktop=update?Convert.ToInt32(Registry.GetValue(@"HKEY_CURRENT_USER\"+Uninstall,"DesktopShortcut",0))==1:
            MessageBox.Show("Create desktop shortcut?","Notes",MessageBoxButtons.YesNo)==DialogResult.Yes;
        Journal(stage,"prepared\n"+old);
        if(update){
            using(var parent=Process.GetProcessById(Int32.Parse(args[2]))){
                Require(String.Equals(parent.MainModule.FileName,Path.Combine(Here,"notes.exe"),StringComparison.OrdinalIgnoreCase));
                Console.WriteLine("READY");Console.Out.Flush();
                Require(Console.ReadLine()=="COMMIT" && parent.WaitForExit(30000));
            }
        }
        foreach(var item in hashes)Require(Digest(Safe(stage,item.Key))==item.Value);
        var token=Guid.NewGuid().ToString("N");
        var launch=new ProcessStartInfo(Path.Combine(stage,"notes.exe")){WorkingDirectory=stage,UseShellExecute=false};
        launch.EnvironmentVariables["NOTES_HEALTH"]=token;
        Journal(stage,"launching\n"+old);
        using(var app=Process.Start(launch)){
            for(int i=0;i<300&&!app.HasExited;i++){
                var ack=Path.Combine(stage,".health-"+token);
                if(File.Exists(ack)){
                    File.Delete(ack);
                    Register(stage,desktop);
                    Journal(stage,"active\n"+old);
                    return 0;
                }
                Thread.Sleep(200);
            }
        }
        throw new InvalidOperationException();
    }
    [STAThread] static int Main(string[] args){
        try {
            if(args.Length==2&&args[0]=="verify"){Verify(args[1]);return 0;}
            if(args.Length==3&&args[0]=="space"){
                Require(new DriveInfo(Path.GetPathRoot(args[1])).AvailableFreeSpace>Int64.Parse(args[2])+1073741824);
                return 0;
            }
            using(var mutex=new Mutex(false,@"Local\LumaNotesInstaller")){
                Require(mutex.WaitOne(0));
                if(args.Length==1&&args[0]=="uninstall"){Remove();return 0;}
                return Install(args);
            }
        } catch(Exception) {
            if(args.Length==0||args[0]=="update"||args[0]=="uninstall")
                MessageBox.Show("Notes setup could not finish. Check permissions, disk space and security policy. Previous program files were retained.","Notes");
            return 1;
        }
    }
}
