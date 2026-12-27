# A pretend GameBanana for Tests/gamebanana.gd: python gamebanana_server.py <port> <work folder>
import time,http.server,json,hashlib,io,os,subprocess,sys,zipfile
port,work=int(sys.argv[1]),sys.argv[2]; os.makedirs(work,exist_ok=True)
INFO=json.dumps({"name":"Test","physics":{"PHYSICS_PARAMETERS":{}}}); PACK=json.dumps({"name":"Pack","description":"x"})
def zipped(files):
    b=io.BytesIO()
    with zipfile.ZipFile(b,'w',zipfile.ZIP_DEFLATED) as z:
        for n,c in files.items(): z.writestr(n,c)
    return b.getvalue()
CODE=zipped({"mods-unpacked/Me-Mod/manifest.json":"{}","mods-unpacked/Me-Mod/mod_main.gd":"extends Node"})
FILES={
 1:("char.zip",zipped({"Hero/CharacterInfo.json":INFO,"Hero/Big.png":"png","Hero/run.exe":"bad","Hero/tool.gd":"bad","README.txt":"hi"})),
 2:("both.zip",zipped({"Folder/Cool Pack/pack_info.json":PACK,"Folder/Cool Pack/Sprites/Players/CustomCharacters/A/CharacterInfo.json":INFO,"Folder/A/CharacterInfo.json":INFO})),
 3:("levels.zip",zipped({"World Pack/pack_info.json":json.dumps({"name":"W","number_of_worlds":1,"levels":["a"]}),"World Pack/a.lvl":"{}","Loose/b.lvl":"{}"})),
 4:("code.zip",CODE), 5:("wrapped.zip",zipped({"Read me.txt":"x","Me-Mod.zip":CODE})),
 6:("evil.zip",zipped({"../../escaped.png":"bad","C:/escaped.png":"bad","/escaped.png":"bad","X/../../escaped.json":"bad","..\\..\\escaped.txt":"bad","Evil/CharacterInfo.json":INFO})),
 7:("empty.zip",zipped({"notes.txt":"x"})), 8:("broken.zip",b"this is not a zip"),
 12:("one.lvl",json.dumps({"Info":{"Name":"One"},"Levels":[{"Data":"A=A=A=A"}]}).encode()), 13:("notes.json",b'{"hello":1}'),
 14:("sloppy.zip",zipped({"Sloppy/pack_info.json":'{"name": "Sloppy", "levels": ["1.lvl"',"Sloppy/1.lvl":"{}"})),
 10:("root.zip",zipped({"CharacterInfo.json":INFO,"Big.png":"png"})), 11:("char2.zip",zipped({"Hero 2/CharacterInfo.json":INFO})),
}
src=os.path.join(work,'src','Seven'); os.makedirs(os.path.join(src,'.git'),exist_ok=True)
for n,c in {"CharacterInfo.json":INFO,"Big.png":"png","bad.exe":"bad",".git/HEAD":"x"}.items(): open(os.path.join(src,n),'w').write(c)
seven=os.path.join(work,'seven.7z'); subprocess.run([r'C:\Windows\System32\tar.exe','--format','7zip','-cf',seven,'-C',os.path.join(work,'src'),'Seven'],check=True)
FILES[9]=("seven.7z",open(seven,'rb').read())
FILES[20]=("slow.zip",zipped({"Slow/CharacterInfo.json":INFO,"Slow/Big.png":os.urandom(200000)}))
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self,*a): pass
    def do_GET(self):
        p=self.path
        if p.startswith('/dl/'):
            body=FILES[int(p[4:])][1]; kind='application/octet-stream'
        else:
            files=[{"_idRow":i,"_sFile":n,"_nFilesize":len(b),"_tsDateAdded":i,"_sMd5Checksum":hashlib.md5(b).hexdigest(),"_sAvResult":"clean","_sAnalysisResult":"ok"} for i,(n,b) in FILES.items()]
            # The list shows one mod per file, numbered from 101.
            if '/Index?' in p: answer={"_aMetadata":{"_nRecordCount":5},"_aRecords":[{"_idRow":100+i,"_sName":FILES[i][0],"_aSubmitter":{"_sName":"Tester"}} for i in ([20] if os.environ.get("SLOW") else [])+[2,4,7,9,1]]}
            elif '/Mod/5/' in p: answer=None
            else: i=int(p.split('/Mod/')[1].split('/')[0])-100; answer={"_idRow":100+i,"_sName":FILES[i][0],"_sDescription":"A test","_aFiles":[files[list(FILES).index(i)]]}
            body=json.dumps(answer or {"_idRow":5,"_sName":"All: of/it","_aFiles":files}).encode(); kind='application/json'
        self.send_response(200); self.send_header('Content-Type',kind); self.send_header('Content-Length',str(len(body))); self.send_header('Access-Control-Allow-Origin','*'); self.end_headers()
        try:
            if p=='/dl/20':
                for at in range(0,len(body),20000): self.wfile.write(body[at:at+20000]); self.wfile.flush(); time.sleep(0.15)
            else: self.wfile.write(body)
        except OSError: pass # The download was cancelled.
http.server.ThreadingHTTPServer(('127.0.0.1',port),H).serve_forever()
