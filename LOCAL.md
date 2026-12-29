# Gerald local coding

From a clean task worktree on the development Mac, run
`~/CodeDev/Jarvis/jarvis.sh local --file src/page.js --limit 1` once this
branch is integrated. Use this branch's executable until then. The queue
must be an ignored prd.json matching the branch, with CU-linked numbered
stories, description, acceptanceCriteria and passes false. For several
files, supply each --file and set file on each story. Use only reviewed
source free of secrets. The worker reads tracked source from HEAD and sends
it with the requested story to the private Mini via the existing SSH alias.
It requires Python 3.9+, llama-completion and the installed coding.gguf.

Each iteration proposes one exact replacement for a small file. Priority
order, up to five iterations. Subsequent changes see earlier edits in memory.
The combined diff goes to stdout after git apply --check. No source writes,
model-suggested commands, automatic pass flags or cloud fallback. Review,
apply, run trusted tests and commit in the supervising workflow. Rejections,
busy engines and oversized contexts require a smaller job or retry.
The local path uses its own inference lock and checks for busy engines.
It does not reserve the shared chat scheduler. Use idle periods.

## Fork review

Keep queue ordering, planning exclusions, clean starts, branch checks and
runner-owned commits with evidence. Upstream's marketplace changes overlap
the fork's existing Jarvis plugin. Preserve its identity. The licence and
PRD indentation change are integrated.

Keep automatic wrapper replacement, ClickUp writes, credential copying,
full-access presets, subscription tuning and approval-command replay outside
the local path. Those legacy behaviours assume a trusted interactive cloud
workflow. Local mode exits into the private adapter before any bootstrap.
The older generic launcher still defaults to Amp for other projects. Never
use that path for Gerald. A clean diff alone is not a passing test.
