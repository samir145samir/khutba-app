"""Audio lab, part 7: is it the setup or the size of the model? The same Cohere
transcripts through Hy-MT3-1.8B as it was asked before, as it is asked now
(phone_prompt.py), as a 4-bit file, and through Gemma 4 E4B (LiteRT-LM). No
graphics card needed: about 10 s per passage on two processor cores.
  python ab_local.py run in.json out.json [--systems old,new,...] [--sermons 5] [--each 10]
  python ab_local.py blind out.json sheet.txt key.json    shuffled, to judge without knowing who wrote what
in.json: {"de":[{"id":"2026-12-04#3","ar":"...","bg":"the two passages before"}]}, in order.
Needs LLAMA_SERVER (path), HY8, HY4 (gguf files), E4B (gemma-4-E4B-it.litertlm), pip install litert-lm-api."""
import sys, json, time, os, random, argparse, subprocess, urllib.request
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); import phone_prompt as P
log = lambda *a: print(time.strftime('%H:%M:%S'), *a, flush=True)

# As compare_local.py asked until 24 Dec 2026, word for word.
OLD = {'التقوى':'Gottesfurcht','بتقوى':'Gottesfurcht','صلى الله عليه وسلم':'Allahs Segen und Frieden auf ihm','رضي الله عنه':'möge Allah mit ihm zufrieden sein','رضي الله عنها':'möge Allah mit ihr zufrieden sein','عليه السلام':'Friede sei mit ihm','عباد الله':'Diener Allahs','أما بعد':'Nun denn','رحمكم الله':'möge Allah sich eurer erbarmen','الدعاء':'das Bittgebet','الرحمن':'der Allerbarmer','الأخلاق':'die Charaktereigenschaften','سيدنا ونبينا محمد':'unser Herr und Prophet Muhammad'}
def old(o, before):
    x, bg = o['ar'], o.get('bg'); g = [(k, v) for k, v in OLD.items() if k in x]
    t = (f'[Background Information]\nFriday sermon (khutbah) in a mosque. {bg}\n\n' if bg else '') + ('Reference the following translations:\n' + '\n'.join(f'{k} translates to {v}' for k, v in g) + '\n\n' if g else '')
    t += ('Please translate the following text into German, taking the provided background information into consideration. ' if bg else 'Translate the following text into German. ') + 'Note that you must ONLY output the translated result without any additional explanation:\n\n' + ('[Source Text]\n' if bg else '') + x
    return dict(messages=[dict(role='user', content=t)], temperature=0, max_tokens=500)
new = lambda o, before: P.hy_mt3(o['ar'], before=before)
source_only = lambda o, before: P.hy_mt3(o['ar'], before=[(a, '') for a, _ in before])
plain = lambda o, before: P.hy_mt3(o['ar'], glossary=False)

def hy(file, ask):
    def start():
        s = subprocess.Popen([os.environ['LLAMA_SERVER'], '--port', '8102', '--jinja', '-m', os.environ[file], '-c', '4096', '--parallel', '1', '-t', str(os.cpu_count())], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        for _ in range(300):
            if s.poll() is not None: raise RuntimeError('llama-server stopped')
            try: urllib.request.urlopen('http://127.0.0.1:8102/health', timeout=2); break
            except OSError: time.sleep(1)
        def one(o, before):
            q = urllib.request.Request('http://127.0.0.1:8102/v1/chat/completions', json.dumps(ask(o, before)).encode(), {'content-type': 'application/json'})
            return json.load(urllib.request.urlopen(q, timeout=600))['choices'][0]['message']['content'].strip()
        return one, lambda: (s.terminate(), s.wait())
    return start
def e4b():
    import litert_lm as L
    e = L.Engine(os.environ['E4B'], backend=L.Backend.CPU(), max_num_tokens=2048, cache_dir=os.environ.get('E4B_CACHE', '/tmp')); e.__enter__()
    def one(o, before):
        system, user = P.gemma(o['ar'], before=before)
        with e.create_conversation(system_message=system, thinking_config=L.ThinkingConfig(enable_thinking=False), sampler_config=L.SamplerConfig(top_k=1, temperature=0.0), max_output_tokens=400) as c:
            r = c.send_message(user)
        parts = r['content'] if isinstance(r, dict) else r.contents
        return ''.join(p.get('text', '') if isinstance(p, dict) else getattr(p, 'text', str(p)) for p in (getattr(parts, 'contents', parts))).strip()
    return one, lambda: e.__exit__(None, None, None)
SYSTEMS = {'old': hy('HY8', old), 'new': hy('HY8', new), 'source_only': hy('HY8', source_only), 'plain': hy('HY8', plain), 'new_q4': hy('HY4', new), 'e4b': e4b}

def run(a):
    D = json.load(open(a.input))['de']; dates = list(dict.fromkeys(o['id'].split('#')[0] for o in D)); random.Random(1).shuffle(dates)
    # From passage 3 on: the opening formulas are the same in every sermon.
    pick = [[o for o in D if o['id'].split('#')[0] == d][2:2 + a.each] for d in sorted(dates[:a.sermons])]
    out = json.load(open(a.output)) if os.path.exists(a.output) else [dict(id=o['id'], ar=o['ar'], bg=o.get('bg', '')) for s in pick for o in s]
    by = {o['id']: o for o in out}
    for k in a.systems.split(','):
        if all(k in o for o in out): continue
        one, stop = SYSTEMS[k](); t = time.time()
        try:
            for s in pick:
                before = []    # its own translations, as in a real khutbah
                for o in s:
                    r = one(o, before); by[o['id']][k] = r; before.append((o['ar'], r))
        finally: stop()
        json.dump(out, open(a.output, 'w'), ensure_ascii=False, indent=1); log(k, 'done,', len(out), 'passages,', round((time.time() - t) / len(out), 1), 's each')

def blind(a):
    out = json.load(open(a.input)); rnd = random.Random(time.time()); key = {}; lines = []
    for o in out:
        ks = [k for k in SYSTEMS if k in o]; rnd.shuffle(ks); key[o['id']] = dict(zip('ABCDEFG', ks))
        lines += [f"## {o['id']}", f"before: {o['bg']}", f"ar: {o['ar']}"] + [f'{c}: {o[k]}' for c, k in key[o['id']].items()] + ['']
    open(a.output, 'w').write('\n'.join(lines)); json.dump(key, open(a.key, 'w'))

p = argparse.ArgumentParser(); s = p.add_subparsers(dest='cmd', required=True)
r = s.add_parser('run'); r.add_argument('input'); r.add_argument('output'); r.add_argument('--systems', default='old,new,new_q4,e4b'); r.add_argument('--sermons', type=int, default=5); r.add_argument('--each', type=int, default=10); r.set_defaults(f=run)
b = s.add_parser('blind'); b.add_argument('input'); b.add_argument('output'); b.add_argument('key'); b.set_defaults(f=blind)
if __name__ == '__main__': a = p.parse_args(); a.f(a)
