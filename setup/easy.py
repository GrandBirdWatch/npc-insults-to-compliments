"""Player entry. The shared chooser is the only source of the target path."""
import argparse
from datetime import datetime
import os
from pathlib import Path
import subprocess
import sys

HERE = Path(__file__).absolute().parent
sys.path.insert(0, str(HERE))
import launcher


def main():
    cli = argparse.ArgumentParser()
    cli.add_argument('action', choices=('install', 'uninstall'))
    cli.add_argument('-Runner', '--runner')
    cli.add_argument('-Plain', '--plain', '-NonInteractive', action='store_true')
    cli.add_argument('-ExpectedProcessId', type=int, default=0)
    args = cli.parse_args()
    try:
        path = launcher.select_launcher('NPC Insults to Compliments', args.action, args.runner, plain=args.plain)
        ps = Path(os.environ['SystemRoot']) / 'System32/WindowsPowerShell/v1.0/powershell.exe'
        command = [ps, '-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-File',
                   HERE.parent / 'installer/Install.ps1', '-Action', args.action.capitalize(), '-Runner', path]
        if args.ExpectedProcessId:
            command.extend(['-ExpectedProcessId', str(args.ExpectedProcessId)])
        with launcher.local_workspace(HERE.parent, path) as work:
            command.extend(['-Work', str(work)])
            with (HERE.parent / 'Install.log').open('a', encoding='utf-8', buffering=1) as log:
                print(f'\n---- {args.action} {datetime.now():%Y-%m-%d %H:%M:%S}', file=log)
                with subprocess.Popen(command, env=dict(os.environ, USERPROFILE=str(work)),
                                      stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                                      stderr=subprocess.STDOUT, text=True, encoding='utf-8', errors='replace') as proc:
                    for line in proc.stdout:
                        print(line, end='', flush=True)
                        log.write(line)
                if proc.returncode:
                    print('See Install.log next to Install.bat.')
                return proc.returncode
    except (launcher.Cancelled, OSError) as error:
        print('STOPPED', error)
        return 1


if __name__ == '__main__':
    sys.exit(main())
