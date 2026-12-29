import contextlib
import io
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

import gerald


class LocalTest(unittest.TestCase):
    def setUp(self):
        folder=tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.addCleanup(os.chdir,os.getcwd())
        os.chdir(folder.name)
        self.branch='feature/demo-CU-1234'
        def git(*args):
            subprocess.run(['git',*args],check=True)
        git('init','-q','-b',self.branch)
        Path('a.js').write_text('const a = 1;\n')
        Path('.gitignore').write_text('/prd.json\n')
        git('add','.gitignore','a.js')
        git('-c','user.name=Fixture','-c','user.email=test@example.invalid','commit','-qm','Test CU-1234')
        self.queue={'branchName':self.branch,'userStories':[
          dict(id='CU-1234-'+str(i),description='fix',passes=False,acceptanceCriteria=['test'])
          for i in (1,2)]}
        self.save()

    def save(self):
        Path('prd.json').write_text(json.dumps(self.queue))

    def test_two_steps_and_no_execution(self):
        replies=iter([dict(before='1',after='2'),dict(before='2',after='3')])
        with contextlib.redirect_stdout(io.StringIO()) as out:
            gerald.run(['a.js'],2,lambda prompt: next(replies))
        self.assertIn('+const a = 3;',out.getvalue())
        self.assertEqual(gerald.git('status','--porcelain'),'')
        self.assertFalse(Path('.codex').exists())

    def test_reject(self):
        for name in ('../outside.js','.env','untracked.js'):
            with self.assertRaises((ValueError,subprocess.CalledProcessError)):
                gerald.run([name],1,lambda _:self.fail())
        with self.assertRaises(ValueError):
            gerald.run(['a.js'],1,lambda _:dict(before='missing',after='new'))
        Path('a.js').write_text('changed')
        with self.assertRaises(ValueError):
            gerald.run(['a.js'],1,lambda _:self.fail())

    def test_no_fallback(self):
        with patch('gerald.subprocess.run',return_value=subprocess.CompletedProcess([],1)) as call:
            with self.assertRaises(ValueError):
                gerald.infer('test')
            self.assertEqual(call.call_count,1)
            self.assertIn('gerald-admin',call.call_args.args[0])
