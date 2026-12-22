#!/bin/bash
# Builds and runs client_test.cpp as a 32-bit and a 64-bit program against the local server.
cd "$(dirname "$0")"; OUT="$(cygpath -m "$PWD/../../../Tools/logs/client_test")"; mkdir -p "$OUT"
VC="$(cygpath -w "$(ls -d /c/Program\ Files/Microsoft\ Visual\ Studio/18/*/VC/Auxiliary/Build | head -1)")"
node local.mjs 8792 > /dev/null & S=$!; sleep 1
for arch in x86 x64; do
  printf '@call "%s\\vcvarsall.bat" %s >nul\r\n@cl /nologo /std:c++17 /EHsc /W4 /utf-8 client_test.cpp /Fe"%s/%s.exe" /Fo"%s/%s.obj"\r\n' "$VC" $arch "$OUT" $arch "$OUT" $arch > "$OUT/$arch.bat"
  cmd //c "$(cygpath -w "$OUT/$arch.bat")" | grep -iE "warning|error"
  node -e '
    const c = require("crypto"), name = process.argv[1];
    const key = c.pbkdf2Sync("pässword 123", "smbde:" + name.toLowerCase(), 100000, 32, "sha256").toString("hex");
    fetch("http://127.0.0.1:8792/v1/signup", { method: "POST", body: JSON.stringify({ username: name, key }) }).then((r) => console.log("made by Node:", r.status));
  ' "Test${arch}x"
  echo "$arch: "; "$OUT/$arch.exe" 8792 "Test$arch" | grep -vE "^PASS" ; "$OUT/$arch.exe" 8792 "again$arch" | grep -c ^PASS
done
kill $S
