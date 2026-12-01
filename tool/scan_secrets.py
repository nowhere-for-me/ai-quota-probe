"""Scan every reachable Git tree; never echo matched content or filenames."""
import re
import subprocess
import sys

PATTERN = (r"gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{30,}|"
           r"sk-([A-Za-z0-9]{28,}|(ws-|sp-|or-)[A-Za-z0-9._-]{10,})|"
           r"(AKID|LTAI)[A-Za-z0-9]{12,}|-----BEGIN ([A-Z0-9 ]+ )?PRIVATE KEY-----|"
           r"sshpass[[:space:]]+-p[[:space:]]+['\"]?[[:alnum:]]{6,}")
PRIVATE_NAME = re.compile(rb"(?:\.(?:jks|keystore|p12|pfx)$|(?:^|/)(?:key\.properties|\.env(?:\.[^/]+)?|secrets\.json)$)", re.I)


def git(*args):
    return subprocess.check_output(['git', *args])


def main():
    trees = set(git('log', '--all', '--format=%T').splitlines())
    if not trees:
        raise RuntimeError('no reachable commits')
    for raw in trees:
        tree = raw.decode('ascii')
        files = git('ls-tree', '-rz', '--name-only', tree).split(b'\0')
        if any(PRIVATE_NAME.search(path) for path in files):
            print('Sensitive filename detected in tree ' + tree, file=sys.stderr)
            return 1
        result = subprocess.run(['git', 'grep', '-I', '-q', '-E', PATTERN, tree, '--'])
        if result.returncode == 0:
            print('Possible credential detected in tree ' + tree, file=sys.stderr)
            return 1
        if result.returncode != 1:
            raise RuntimeError('git grep failed')
    print(f'Scanned {len(trees)} distinct tracked trees.')
    return 0


if __name__ == '__main__':
    sys.exit(main())
