#!/usr/bin/env python3
"""wb-check.py RUNDIR WBDIR: the WorldBench repo's own key-free checks on a take's world.html, and the take's first-file time.

RUNDIR is record-tongs.sh's mistral5 directory (work/, task-proxy/, meta.json); WBDIR is fetch-worldbench.sh's output (checks/structural.py and
harness/world_lint.py at the pinned commit, loaded by path: nothing else of the repo is needed). Prints one JSON object (also written to
RUNDIR/check-wb.json): check_input_ready on work/, lint_world_html on work/world.html (the repo's structure and `node --check` findings), the
file's bytes and lines, and the first write or edit of world.html seen in the proxy log (request number, seconds after the task started, that
request's completion tokens). The repo's LLM judge (Gemini keys) and its capture are NOT run: this script says so in `not_run`.
Exit 0 whatever the findings (they are data); 66 for a missing input.
"""
import importlib.util, json, os, sys


def load(path, name):
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    sys.modules[name] = mod
    spec.loader.exec_module(mod)
    return mod


def first_write(run, page):
    meta = json.load(open(os.path.join(run, 'meta.json')))
    t0 = meta['t_task_start']
    rows = [json.loads(l) for l in open(os.path.join(run, 'task-proxy', 'index.jsonl')) if l.strip()]
    for r in sorted((r for r in rows if r.get('method') == 'POST'), key=lambda r: r['n']):
        sse = os.path.join(run, 'task-proxy', f'resp-{r["n"]:03d}.sse')
        if not os.path.exists(sse):
            continue
        args = {}
        for ev in open(sse).read().split('\n\n'):
            for line in ev.split('\n'):
                if line.startswith('data:') and '[DONE]' not in line:
                    try:
                        o = json.loads(line[5:])
                    except ValueError:
                        continue
                    for ch in o.get('choices', []):
                        for tc in (ch.get('delta') or {}).get('tool_calls') or []:
                            a = args.setdefault(tc.get('index', 0), {'name': '', 'args': ''})
                            f = tc.get('function') or {}
                            a['name'] += f.get('name') or ''
                            a['args'] += f.get('arguments') or ''
        for a in args.values():
            if a['name'] in ('write', 'edit') and page in a['args'][:200]:
                return {'request': r['n'], 'tool': a['name'], 'seconds_after_task_start': round((r['t_end'] - t0) / 1000, 1),
                        'completion_tokens': (r.get('usage') or {}).get('completion_tokens'), 'argument_bytes': len(a['args'])}
    return None


def main():
    if len(sys.argv) != 3:
        print(__doc__, file=sys.stderr)
        return 64
    run, wb = sys.argv[1:]
    page = os.environ.get('WB_PAGE', 'world.html')  # the pinned repo reads world.html; the override is for testing on another page
    work = os.path.join(run, 'work')
    for need in (os.path.join(wb, 'checks', 'structural.py'), os.path.join(wb, 'harness', 'world_lint.py'), os.path.join(run, 'meta.json'), work):
        if not os.path.exists(need):
            print(f'wb-check.py: {need} is missing', file=sys.stderr)
            return 66
    structural = load(os.path.join(wb, 'checks', 'structural.py'), 'wb_structural')
    lint = load(os.path.join(wb, 'harness', 'world_lint.py'), 'wb_world_lint')
    ready = structural.check_input_ready(work)
    out = {'repo_checks': {'check_input_ready': {'passed': ready.passed, 'reason': ready.reason}},
           'not_run': 'the repo judge (Gemini keys: none here) and its capture; check_world\'s Chromium console pass (needs the repo\'s Python stack): '
                      'the take\'s own capture (shot) reports console errors instead'}
    path = os.path.join(work, page)
    if os.path.isfile(path):
        html = open(path, encoding='utf-8', errors='replace').read()
        findings = lint.lint_world_html(html)
        out['repo_checks']['lint_world_html'] = {'findings': findings, 'has_syntax_error': lint.has_syntax_error(findings)}
        out['file'] = {'path': page, 'bytes': os.path.getsize(path), 'lines': html.count('\n') + 1}
    out['folder'] = sorted((n, os.path.getsize(os.path.join(work, n))) for n in os.listdir(work))
    out['first_write'] = first_write(run, page)
    json.dump(out, open(os.path.join(run, 'check-wb.json'), 'w'), indent=1)
    print(json.dumps(out))
    return 0


sys.exit(main())
