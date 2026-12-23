# A pretend GitHub for the updater: python update_server.py <port> [folder with real files to offer]
# The first part of the address chooses what it does, such as /new or /private.
import http.server,json,hashlib,sys,os
port=int(sys.argv[1]); base=f'http://127.0.0.1:{port}'
FILES={'SMB-Windows-Setup.exe':b'windows','SMB-Linux.run':b'linux'}
PATCHES={'patch':'SMB-99.0.0-Update-from-1.0.0.zip','latepatch':'SMB-99.0.0-Update-from-98.0.0.zip'}
if len(sys.argv)>2: FILES={n:open(os.path.join(sys.argv[2],n),'rb').read() for n in os.listdir(sys.argv[2])}
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self,*a): pass
    def do_GET(self):
        kind,_,rest=self.path[1:].partition('/'); code=200
        if rest.startswith('files/'):
            body=FILES.get(rest[6:],b'patch')
            if kind=='missing': code=404
        elif kind in('private','limit'): code={'private':404,'limit':403}[kind]; body=b'{"message":"no"}'
        elif kind=='nonsense': body=b'<html>'
        else:
            at='https://example.com/x' if kind=='elsewhere' else f'{base}/{kind}/files'
            files=[{'name':n,'size':len(b),'browser_download_url':f'{at}/{n}','digest':'sha256:'+hashlib.sha256(b if kind!='damaged' else b'x').hexdigest()} for n,b in [*FILES.items(),*([(PATCHES[kind],b'patch')] if kind in PATCHES else [])]]
            if kind=='unchecked': [f.update(digest=None) for f in files]
            body=json.dumps({'tag_name':'v0.9.0' if kind=='old' else 'v99.0.0','assets':files}).encode()
        self.send_response(code); self.send_header('Content-Length',str(len(body))); self.end_headers(); self.wfile.write(body)
http.server.ThreadingHTTPServer(('127.0.0.1',port),H).serve_forever()
