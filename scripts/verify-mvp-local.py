#!/usr/bin/env python3
"""Verify the actual images with PostgreSQL and an owner without SUPERUSER. No AWS access."""
import argparse
import json
from pathlib import Path
import secrets
import subprocess
import sys
import tempfile
import time


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--backend-image', default='smartway-backend:mvp-security')
    parser.add_argument('--bootstrap-image', default='smartway-database-bootstrap:mvp')
    args = parser.parse_args()
    suffix = secrets.token_hex(5)
    network, db, api, volume = [f'smartway-mvp-{label}-{suffix}' for label in ['network', 'db', 'api', 'tmp']]

    def docker(*command, check=True):
        result = subprocess.run(['docker', *command], capture_output=True, text=True)
        if check and result.returncode:
            raise RuntimeError(result.stderr or result.stdout)
        return result

    with tempfile.TemporaryDirectory(prefix='smartway-mvp-local-') as directory:
        root = Path(directory)
        owner_password, app_password = secrets.token_urlsafe(24), secrets.token_urlsafe(24)

        def write(name, content):
            path = root / name
            path.write_text(content)
            path.chmod(0o600)
            return str(path)

        owner_sql = write('owner.sql', "CREATE ROLE smartway_owner LOGIN CREATEROLE PASSWORD '" +
                          owner_password + "';\nALTER DATABASE smartway OWNER TO smartway_owner;\n")
        pg_env = write('postgres.env', f'POSTGRES_DB=smartway\nPOSTGRES_USER=postgres\nPOSTGRES_PASSWORD={owner_password}\n')
        init_env = write('bootstrap.env', f'PGHOST={db}\nPGDATABASE=smartway\nPGUSER=smartway_owner\nPGPASSWORD={owner_password}\nAPP_DB_PASSWORD={app_password}\nPGSSLMODE=disable\n')
        api_env = write('api.env', f'SPRING_PROFILES_ACTIVE=cloud\nSPRING_SERVLET_ENCODING_CHARSET=UTF-8\nSPRING_SERVLET_ENCODING_FORCE_RESPONSE=true\nSPRING_DATASOURCE_URL=jdbc:postgresql://{db}:5432/smartway\nSPRING_DATASOURCE_USERNAME=smartway_app\nSPRING_DATASOURCE_PASSWORD={app_password}\nSMARTWAY_FRONTEND_ORIGIN=http://localhost:4300\n')
        try:
            docker('network', 'create', network)
            docker('volume', 'create', volume)
            docker('run', '-d', '--name', db, '--network', network, '--env-file', pg_env,
                   '--mount', f'type=bind,source={owner_sql},target=/test/owner.sql,readonly',
                   '--tmpfs', '/var/lib/postgresql/data:rw,size=256m',
                   'postgres:17-alpine@sha256:cc4e2396139bef278ab10859a6c70354cdf388d845381a01ca0aadce12f104c0')
            for _ in range(60):
                if docker('exec', db, 'pg_isready', '-h', '127.0.0.1', '-U', 'postgres', '-d', 'smartway', check=False).returncode == 0:
                    break
                time.sleep(1)
            else:
                raise RuntimeError('PostgreSQL did not become ready')
            docker('exec', db, 'psql', '-U', 'postgres', '-d', 'smartway', '-v', 'ON_ERROR_STOP=1', '-f', '/test/owner.sql')
            for _ in range(2):
                docker('run', '--rm', '--read-only', '--cap-drop', 'ALL', '--network', network,
                       '--env-file', init_env, args.bootstrap_image)
            docker('run', '-d', '--name', api, '--network', network, '--read-only', '--cap-drop', 'ALL',
                   '--security-opt', 'no-new-privileges:true', '--memory', '768m',
                   '--mount', f'type=volume,source={volume},target=/app/tmp', '--env-file', api_env,
                   '-p', '127.0.0.1::8080', args.backend_image)
            for _ in range(90):
                response = docker('exec', api, 'curl', '-fsS', '--max-time', '3',
                                  'http://localhost:8080/actuator/health/readiness', check=False)
                if response.returncode == 0 and json.loads(response.stdout) == {'status': 'UP'}:
                    break
                time.sleep(1)
            else:
                raise RuntimeError('API did not become ready: ' + docker('logs', api, check=False).stdout)
            port = docker('port', api, '8080/tcp').stdout.strip().rsplit(':', 1)[1]
            smoke = Path(__file__).with_name('smoke-api.py')
            subprocess.run([sys.executable, str(smoke), 'http://127.0.0.1:' + port,
                            '--allow-local-http', '--expected-origin', 'http://localhost:4300', '--write-test'], check=True)
            ownership = docker('exec', db, 'psql', '-U', 'postgres', '-d', 'smartway', '-Atq', '-c',
                               "SELECT count(*) FROM pg_tables WHERE schemaname='public' AND tableowner='smartway_app'; "
                               "SELECT rolsuper,rolcreatedb,rolcreaterole FROM pg_roles WHERE rolname='smartway_app';").stdout.strip()
            assert ownership == '4\nf|f|f', ownership
            docker('exec', api, 'sh', '-c', 'test "$(id -u)" = 10001 && test -w /app/tmp')
            print('PASS: startup SQL, limited app role, repeated bootstrap, POST persistence and non-root image.')
        finally:
            docker('rm', '-fv', api, db, check=False)
            docker('volume', 'rm', volume, check=False)
            docker('network', 'rm', network, check=False)


if __name__ == '__main__':
    main()
