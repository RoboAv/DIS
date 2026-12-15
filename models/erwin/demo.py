"""Manage the local Windows PostgreSQL 18 instance used in chapter 6."""

import argparse
import os
from pathlib import Path
import secrets
import subprocess
import sys


HERE = Path(__file__).resolve().parent
BIN = Path(os.environ['ProgramFiles']) / 'PostgreSQL' / '18' / 'bin'
HOME = Path(os.environ['LOCALAPPDATA']) / 'DIS' / 'validation_credit'
HOST, PORT = '127.0.0.1', '55432'
DB, OWNER = 'validation_credit', 'validation_owner'
ENV = {k: v for k, v in os.environ.items() if not k.upper().startswith('PG')}
ENV.update(PGHOST=HOST, PGPORT=PORT, PGUSER=OWNER, PGDATABASE=DB,
           PGCLIENTENCODING='UTF8', PGPASSFILE=str(HOME / 'pgpass.conf'))


def run(program, *args, **kwargs):
    return subprocess.run([BIN / (program + '.exe'), *args], env=ENV, check=True, **kwargs)


def sql(*args, **kwargs):
    run('psql', '-X', '-w', '-v', 'ON_ERROR_STOP=1', *args, **kwargs)


def start():
    if subprocess.run([BIN / 'pg_ctl.exe', '-D', 'data', 'status'],
                      cwd=HOME, stdout=subprocess.DEVNULL).returncode:
        run('pg_ctl', '-D', 'data', '-l', 'postgres.log', '-w', 'start', cwd=HOME)


def initialize():
    if HOME.exists():
        sys.exit(f'{HOME} already exists. Use start or check. No data changed.')
    HOME.mkdir(parents=True)
    admin, owner = secrets.token_hex(24), secrets.token_hex(24)
    # Keep credentials in the Windows user profile, outside the repository.
    (HOME / 'pgpass.conf').write_text(
        f'{HOST}:{PORT}:{DB}:{OWNER}:{owner}\n{HOST}:{PORT}:*:postgres:{admin}\n',
        encoding='ascii')
    initial = HOME / 'initial.txt'
    initial.write_text(admin + '\n', encoding='ascii')
    try:
        run('initdb', '-D', 'data', '-U', 'postgres', '-E', 'UTF8', '--locale=C',
            '--auth=scram-sha-256', '--pwfile=initial.txt', cwd=HOME)
    finally:
        initial.unlink()
    with (HOME / 'data' / 'postgresql.conf').open('a', encoding='ascii') as config:
        config.write(f"\nlisten_addresses = '{HOST}'\nport = {PORT}\n")
    start()
    sql('-U', 'postgres', '-d', 'postgres', '-f', 'create_database.sql', cwd=HERE)
    sql('-U', 'postgres', '-d', DB, cwd=HERE,
        input=f"ALTER ROLE {OWNER} PASSWORD '{owner}';\n".encode())
    sql('-f', 'install_physical_schema.sql', '-f', 'load_demo.sql', cwd=HERE)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('action', choices=['init', 'start', 'stop', 'check', 'psql',
                                           'queries', 'evidence', 'backup'])
    action = parser.parse_args().action
    if action == 'init':
        initialize()
    elif not (HOME / 'data' / 'PG_VERSION').is_file():
        sys.exit('Run demo.py init first.')
    elif action == 'stop':
        run('pg_ctl', '-D', 'data', '-m', 'smart', '-w', 'stop', cwd=HOME)
        return
    else:
        start()
    if action == 'psql':
        sql()
    elif action == 'queries':
        sql('-f', 'validation_queries.sql', cwd=HERE)
    elif action == 'evidence':
        subprocess.run([sys.executable, 'build_evidence.py', '--psql', BIN / 'psql.exe',
                        '--font', 'C:/Windows/Fonts/consola.ttf'], cwd=HERE, env=ENV, check=True)
    elif action == 'backup':
        run('pg_dump', '-w', '-Fc', '--no-privileges', '-f', 'validation_credit.dump', cwd=HERE)
    elif action in ('init', 'check'):
        sql('-f', 'verify_demo.sql', cwd=HERE)
    else:
        sql('-c', 'SELECT current_database(), current_user, inet_server_port();')


if __name__ == '__main__':
    main()
