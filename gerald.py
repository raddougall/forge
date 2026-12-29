"""Local Jarvis lane. Only send explicit, tracked source files to Gerald."""
import argparse
import difflib
import json
from pathlib import Path
import re
import shlex
import subprocess
import sys

# Literal command, never interpolated task text. Prompts go through stdin.
MINI = r"""
import json, os, pathlib, subprocess, sys, tempfile, fcntl
root=pathlib.Path.home()/'Library/Application Support/GeraldInference'
assets=root/'assets'
with (root/'jarvis-inference.lock').open('a') as lock:
    fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
    running=subprocess.check_output(['/bin/ps','-axo','comm='],text=True)
    if any(s.endswith(('/llama-server','/llama-completion','/ollama')) for s in running.splitlines()):
        sys.exit('Mini busy. Try again later.')
    with tempfile.NamedTemporaryFile(mode='wb') as prompt:
        prompt.write(sys.stdin.buffer.read(32768))
        prompt.flush()
        schema={'type':'object','properties':{'before':{'type':'string'},'after':{'type':'string'}},
                'required':['before','after'],'additionalProperties':False}
        args=[str(assets/'engine/llama-completion'),'-m',str(assets/'coding.gguf'),
              '--offline','--no-warmup','--no-conversation','--no-display-prompt',
              '--no-perf','-c','4096','-n','768','--temp','0',
              '-f',prompt.name,'--json-schema',json.dumps(schema)]
        result=subprocess.run(args,stdin=subprocess.DEVNULL,stdout=subprocess.PIPE,
                              stderr=subprocess.DEVNULL,timeout=180,check=True)
        print(result.stdout.decode().strip().removesuffix("[end of text]").strip())
"""


def infer(prompt):
    result=subprocess.run(['/usr/bin/ssh','-T','-o','BatchMode=yes','-o','ConnectTimeout=8',
                           'gerald-admin','/usr/bin/python3 -I -c '+shlex.quote(MINI)],
                          input=prompt,text=True,capture_output=True,timeout=205)
    if result.returncode:
        raise ValueError('Mini busy or offline. No fallback.')
    return json.loads(result.stdout.strip())


def git(*args):
    return subprocess.check_output(['git',*args],text=True).strip()


def propose(story, path, source, model):
    data=json.dumps({'task':story['description'],'checks':story['acceptanceCriteria'],
                     'file':path,'source':source},ensure_ascii=False)
    if len(data.encode())>8000 or '<|' in data:
        raise ValueError('Split the task or remove template markers')
    prompt=('<|im_start|>system\nYou are a coding assistant. Return JSON only. '
            'before must be one exact unique contiguous substring of the source, '
            'after its corrected replacement. Preserve indentation. No markdown.'
            '<|im_end|>\n<|im_start|>user\n'+data+
            '<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n\n')
    response=model(prompt)
    old,new=response['before'],response['after']
    if not isinstance(old,str) or not old.strip() or source.count(old)!=1 or not isinstance(new,str) or old==new or '\0' in new:
        raise ValueError('Ambiguous or empty edit')
    return source.replace(old,new,1)


def run(files,limit,model=infer):
    if git('rev-parse','--show-prefix') or git('status','--porcelain'):
        raise ValueError('Start at a clean task worktree root')
    branch=git('branch','--show-current')
    match=re.fullmatch(r'(?:dev|fix|feature|ralph)/.+-(CU-[a-z0-9]+)',branch)
    queue=Path('prd.json')
    if not match or queue.is_symlink() or not queue.is_file() or git('check-ignore','prd.json')!='prd.json':
        raise ValueError('Expected an ignored queue and a dedicated task branch')
    cfg=json.loads(queue.read_text())
    if cfg['branchName']!=branch:
        raise ValueError('Branch mismatch')
    stories=[s for s in cfg['userStories'] if s.get('passes') is False and
             not (s.get('planning') or s.get('skip') or str(s.get('clickupStatus')).lower()=='planning'
                  or str(s.get('notes','')).startswith('BLOCKED:'))]
    stories.sort(key=lambda s:s.get('priority',999))
    if not stories:
        raise ValueError('No ready story')
    original,updates={},{}
    for story in stories[:limit]:
        sid=story['id']
        if not re.fullmatch(match[1]+r'-[0-9]+',sid):
            raise ValueError('Story does not match task')
        name=story.get('file',files[0] if len(files)==1 else '')
        path=Path(name)
        if (name not in files or not re.fullmatch(r'[A-Za-z0-9_][A-Za-z0-9_./-]*',name)
            or path.resolve()!=Path.cwd()/path or any(p.startswith('.') for p in path.parts)
            or path.suffix not in {'.mjs','.js','.ts','.py','.css','.html','.swift','.cjs'}
            or not path.is_file() or path.stat().st_size>8000):
            raise ValueError('Choose a small tracked source file explicitly')
        if name not in original:
            original[name]=subprocess.check_output(['git','show','HEAD:'+name]).decode()
        updates[name]=propose(story,name,updates.get(name,original[name]),model)
    patch=''.join(''.join(difflib.unified_diff(original[k].splitlines(True),v.splitlines(True),
                    fromfile='a/'+k,tofile='b/'+k)) for k,v in updates.items())
    if not patch:
        raise ValueError('No net change')
    subprocess.run(['git','apply','--check','--whitespace=error','-'],input=patch,text=True,check=True)
    print(patch,end='')


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--file',action='append',required=True)
    parser.add_argument('--limit',type=int,choices=range(1,6),default=1)
    args=parser.parse_args()
    try:
        run(args.file,args.limit)
    except (ValueError,KeyError,TypeError,subprocess.SubprocessError,OSError) as exc:
        sys.exit('Local proposal failed: '+(str(exc) if type(exc) is ValueError else type(exc).__name__))
