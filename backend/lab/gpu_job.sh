# Rented GPU: both phone-sized translators over the encrypted requests. PASS decrypts the input; results go to the private folder /out.
set -e; mkdir -p /w; cd /w; export SERVER_ARGS="-ngl 99"
command -v python3 openssl curl || { apt-get update -qq; apt-get install -yqq python3 openssl curl > /dev/null; }
R=https://raw.githubusercontent.com/samir145samir/khutba-app/claude/project-thread-n72gom
curl -sSfLO $R/backend/lab/phone_models.py; curl -sSfLO $R/lab-run/vorversuch.enc
openssl enc -d -aes-256-cbc -pbkdf2 -in vorversuch.enc -out in.json -pass env:PASS
L=$(find / -name 'libllama-server-impl.so*' -not -path '/proc/*' 2>/dev/null | head -1 || true); export LD_LIBRARY_PATH=/app:$(dirname "${L:-/app/x}"):$LD_LIBRARY_PATH
S=$(command -v llama-server || echo /app/llama-server); $S --version 2>&1 | tail -2; nvidia-smi -L
for M in "hy mradermacher/Hy-MT3-7B-i1-GGUF/resolve/main/Hy-MT3-7B.i1-IQ4_XS.gguf" "gemma unsloth/gemma-4-12b-it-GGUF/resolve/main/gemma-4-12b-it-UD-IQ3_XXS.gguf"; do
  set -- $M; curl -sSfL --retry 5 -o m.gguf https://huggingface.co/$2; sha256sum m.gguf
  python3 phone_models.py $1 0 1 m.gguf $S in.json $1.json || tail -20 server.log
  python3 -c "import json,sys;d=json.load(open('$1.json'));json.dump({k:v['de'] if v['stop']=='stop' else [v['de'],v['stop']] for k,v in d.items()},open('/out/$1.json','w'),ensure_ascii=False,separators=(',',':'))"
done; echo RUN DONE
