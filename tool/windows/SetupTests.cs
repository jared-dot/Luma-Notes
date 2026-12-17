using System;
using System.IO;
using System.IO.Compression;
using System.Collections.Generic;
using System.Security.Cryptography;

class SetupTests {
    static void Reject(Action action){
        try { action(); } catch(InvalidDataException){return;}
        throw new Exception("Unsafe update was accepted");
    }
    static void Main(){
        var root=Path.Combine(Path.GetTempPath(),"Notes test "+Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(root);
        try {
            foreach(var path in new[]{@"..\notes.exe","./x","/absolute","data/../outside",@"C:\bad","c:relative",@"\\host\share\file","a:b","con.txt","a/AUX","a/COM1.txt","a/file. ","trailing.","a//b"})
                Reject(()=>NotesSetup.Safe(root,path));
            if(NotesSetup.Safe(root,"data/app.so")!=Path.Combine(root,"data","app.so"))throw new Exception("Valid path rejected");
            var file=Path.Combine(root,"Notes-Windows-x64-portable.zip");
            foreach(var scenario in new[]{"duplicate","link","junction","bomb","digest"}){
                using(var output=File.Create(file))
                using(var zip=new ZipArchive(output,ZipArchiveMode.Create)){
                    var e=zip.CreateEntry("data/test");
                    if(scenario=="duplicate")zip.CreateEntry("DATA/Test");
                    if(scenario=="link")e.ExternalAttributes=unchecked((int)0xa1ff0000);
                    if(scenario=="junction")e.ExternalAttributes=1024;
                    if(scenario=="bomb")using(var s=e.Open()){s.Write(new byte[3000000],0,3000000);}
                }
                var m=new Dictionary<string,object>{{"size",(int)new FileInfo(file).Length},{"sha256",scenario=="digest"?"tampered":NotesSetup.Digest(file)}};
                Reject(()=>NotesSetup.Extract(root,root,m));
                if(Directory.Exists(Path.Combine(root,"data")))throw new Exception("Extracted before validation");
            }
            using(var rsa=new RSACryptoServiceProvider(3072,new CspParameters(24))){
                rsa.PersistKeyInCsp=false;
                var bytes=new byte[]{1,2,3};
                var sig=rsa.SignData(bytes,"SHA256");
                var pin=rsa.ToXmlString(false);
                NotesSetup.Authenticate(bytes,sig,pin);
                bytes[1]++;
                Reject(()=>NotesSetup.Authenticate(bytes,sig,pin));
            }
            Console.WriteLine("Notes setup path, archive, digest and RSA tests passed");
        } finally {Directory.Delete(root,true);}
    }
}
