# Integração com o backend

A versão `57dccc0` foi validada com PostgreSQL, readiness, rotas, escrita de observação e CORS.
O escopo atual altera somente Dockerfile e pipeline do backend. Java, pom, propriedades e SQL
permanecem sob responsabilidade da equipe. O relatório de segurança registra dependências que
precisam ser atualizadas antes da produção; scanner bloqueia HIGH/CRITICAL.

| Interface | Contrato |
| --- | --- |
| Imagem | Linux amd64, ECR, referência sha256 |
| Processo | Porta 8080, UID/GID 10001, filesystem somente leitura, `/app/tmp` gravável |
| Configuração | SPRING_DATASOURCE_URL/USERNAME/PASSWORD e SMARTWAY_FRONTEND_ORIGIN |
| Saúde | `/actuator/health/readiness` e `/actuator/health/liveness` |
| TLS RDS | Bundle `/app/rds-ca.pem`, JDBC `verify-full` |
| Banco MVP | `smartway_app` criado por tarefa privada; schema.sql/data.sql executados pela API |
| Escala MVP | Uma tarefa; não escalar o modo startup para múltiplas réplicas |
| Acesso | Público sem login, conforme decisão do usuário; CORS não é autenticação |

O modo de migração controlada permanece preparado para evolução, mas exige imagem/comando reais
entregues pelo backend. Seed não foi separado nesta entrega. O frontend permanece fora da infra
e recebe a URL HTTPS do seu ambiente pelo mecanismo do próprio projeto.
