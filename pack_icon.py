import struct,sys,pathlib
root=pathlib.Path(sys.argv[1])
types=['icp4','ic11','icp5','ic12','ic07','ic13','ic08','ic14','ic09','ic10']
parts=[]
for s in [16,32,128,256,512]:
 for ext in ['', '@2x']:
    data=(root/('icon_%dx%d%s.png'%(s,s,ext))).read_bytes()
    assert data.startswith(b'\x89PNG')
    parts.append(struct.pack('>4sI',types[len(parts)].encode(),len(data)+8)+data)
body=b''.join(parts)
pathlib.Path(sys.argv[2]).write_bytes(struct.pack('>4sI',b'icns',len(body)+8)+body)
