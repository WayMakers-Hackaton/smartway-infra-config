# Integração com o backend

Em 10/12/2026 o backend foi atualizado para Spring Boot 4.0.10, Springdoc 3.0.3 e Jackson 3.
Imports, configuração de datas e pacote de MockMvc foram adaptados; regras de negócio, schema e
seed foram preservados. Os cinco testes Java e a integração real com PostgreSQL passaram,
incluindo readiness, rotas, escrita, histórico, CORS e role limitada. O scan da nova imagem não
encontrou HIGH/CRITICAL; a pipeline continua bloqueando imagens com esses achados.

O cliente confirmado para esta implantação é Flutter nativo, sem site/Flutter Web. Não depende
de CORS; `frontend_origin` permanece restrito ao endereço de testes locais. Cada aplicativo deve
usar a URL HTTPS do ambiente correspondente.

| Interface | Contrato |
| --- | --- |
| Imagem | Linux amd64, ECR, referência sha256 |
| Processo | Porta 8080, UID/GID 10001, filesystem somente leitura, `/app/tmp` gravável |
| Configuração | SPRING_DATASOURCE_URL/USERNAME/PASSWORD e SMARTWAY_FRONTEND_ORIGIN |
| Saúde | `/actuator/health/readiness` e `/actuator/health/liveness` |
| JSON | Bytes UTF-8 e `Content-Type: application/json;charset=UTF-8` explícito para visualizadores de navegador |
| TLS RDS | Bundle `/app/rds-ca.pem`, JDBC `verify-full` |
| Banco MVP | `smartway_app` criado por tarefa privada; schema.sql/data.sql executados pela API |
| Escala MVP | Uma tarefa; não escalar o modo startup para múltiplas réplicas |
| Acesso | Público sem login, conforme decisão do usuário; CORS não é autenticação |

O modo de migração controlada permanece preparado para evolução, mas exige imagem/comando reais
entregues pelo backend. Seed não foi separado nesta entrega. O frontend permanece fora da infra
e recebe a URL HTTPS do seu ambiente pelo mecanismo do próprio projeto.

## Codificação de texto

Os dados e os bytes da API já continham `Praça Central` corretamente. Um visualizador de navegador
interpretava os bytes UTF-8 como Latin-1, exibindo `PraÃ§a Central` quando o cabeçalho era apenas
`application/json`. A configuração de execução agora define `SPRING_SERVLET_ENCODING_CHARSET=UTF-8`
e `SPRING_SERVLET_ENCODING_FORCE_RESPONSE=true`, propriedades do Spring Boot 4.
O smoke test exige o charset explícito e confere o destino com acento. Não houve conversão ou
reescrita dos dados do banco, nem alteração do contrato JSON.
