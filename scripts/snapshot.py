"""Publish only the committed, explicitly selected public manuscripts."""
import json
from pathlib import Path
from subprocess import check_output

def git(*args):
    return check_output(["git", *args])

def snapshot(rev, path):
    data = git("show", f"{rev}:{path}")
    record = json.loads(check_output([".build/journal"], input=data))
    record.update(rev=rev, path=path)
    return record

path = "docs/journal/SESSION.md"
if git("rev-parse", "--is-shallow-repository").strip() == b"true":
    raise SystemExit("Use a full clone to replay history")
revs = git("log", "--reverse", "--format=%H", "--", path).decode().splitlines()
case = "Examples/ClassClosure/report.md"
example = git("log", "-1", "--format=%H", "--", case).decode().strip()
records = dict(history=[snapshot(rev,path) for rev in revs], example=snapshot(example,case))
Path("docs/editions.json").write_text(json.dumps(records, indent=2, sort_keys=True)+"\n")
