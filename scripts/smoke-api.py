#!/usr/bin/env python3
"""Check the MVP API; writing a demo observation requires --write-test."""
import argparse
import json
from urllib.parse import urlencode, urlsplit
from urllib.request import Request, urlopen


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('url', help='HTTPS origin, without /api')
    parser.add_argument('--write-test', action='store_true')
    parser.add_argument('--allow-local-http', action='store_true')
    parser.add_argument('--expected-origin')
    args = parser.parse_args()
    base = args.url.rstrip('/')
    parsed = urlsplit(base)
    if parsed.scheme != 'https' and not (args.allow_local_http and parsed.scheme == 'http'
                                        and parsed.hostname in {'localhost', '127.0.0.1', '::1'}):
        parser.error('Use HTTPS; HTTP is allowed only for an explicit loopback test.')

    def request(path, body=None):
        data = None if body is None else json.dumps(body).encode()
        req = Request(base + path, data=data, headers={'Content-Type': 'application/json'} if data else {})
        with urlopen(req, timeout=40) as response:
            if path.startswith('/api/'):
                assert response.headers.get_content_type() == 'application/json', 'API must return JSON'
                assert response.headers.get_content_charset() == 'utf-8', 'API must explicitly declare UTF-8 for browser compatibility'
            return response.status, json.load(response)

    for endpoint in ['readiness', 'liveness']:
        status, result = request('/actuator/health/' + endpoint)
        assert status == 200 and result == {'status': 'UP'}, endpoint
    status, destinations = request('/api/destinos')
    assert status == 200 and 'Praça Central' in destinations
    query = urlencode({'origem': 'Terminal', 'destino': 'Praça Central', 'evitar': 'DEGRAU,SEM_RAMPA'})
    status, routes = request('/api/rotas?' + query)
    assert status == 200 and len(routes) == 2 and routes[0]['resumo']['totalMetros'] == 325
    result = {'url': base, 'readiness': 'UP', 'liveness': 'UP', 'routes': len(routes), 'response_charset': 'utf-8', 'accented_destination': 'Praça Central', 'write_test': False}
    if args.expected_origin:
        with urlopen(Request(base + '/api/destinos', headers={'Origin': args.expected_origin}), timeout=20) as response:
            assert response.headers.get('Access-Control-Allow-Origin') == args.expected_origin
        result['cors'] = args.expected_origin
    if args.write_test:
        _, before = request('/api/trechos/2/observacoes')
        status, created = request('/api/trechos/2/observacoes', {
            'piso': 'REGULAR', 'temDegrau': False, 'temRampa': True, 'bloqueado': False,
            'descricao': 'Verificação técnica explícita do MVP.'})
        assert status == 201 and isinstance(created['id'], int)
        _, after = request('/api/trechos/2/observacoes')
        assert len(after) == len(before) + 1 and after[0]['id'] == created['id']
        result.update(write_test=True, observation_id=created['id'])
    print(json.dumps(result, ensure_ascii=False, indent=2))


if __name__ == '__main__':
    main()
