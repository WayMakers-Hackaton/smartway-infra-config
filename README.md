# SmartWay — infraestrutura do MVP

Terraform, Docker e operação da API. Código de negócio, schema e seed pertencem ao repositório
`../smartway-backend`; nesta preparação ele recebe somente ajustes de Dockerfile e pipeline.

O MVP usa **uma VPC compartilhada** em `us-east-1`. Develop e produção têm banco, credenciais,
security groups, ECR, ECS e ALB próprios. Produção começa com uma tarefa e RDS Single-AZ:
não oferece alta disponibilidade. O modo `ha` fica preparado para uma evolução posterior.

A API continua pública e sem login por decisão do projeto. `schema.sql` e `data.sql` continuam
executados na inicialização; esse modo exige uma única tarefa e não inclui separação de seed.

## Retomar o deploy

Siga [o roteiro de retomada](docs/retomada-producao.md), incluindo pendências, comandos e validações.
O relatório [de segurança](docs/security-scan-2026-12-10.json) registra 33 achados HIGH/CRITICAL nas
dependências Java da versão testada. O publicador e a CI bloqueiam imagens com esses achados.
A equipe do backend precisa corrigir as dependências antes da publicação em produção.

| Root Terraform | Responsabilidade / chave de state |
| --- | --- |
| `bootstrap` | Bucket protegido / `bootstrap/terraform.tfstate` |
| `environments/shared-network` | VPC, subnets e endpoints / `shared-network/terraform.tfstate` |
| `environments/develop` | Recursos exclusivos de develop / `develop/terraform.tfstate` |
| `environments/production` | Recursos exclusivos de produção / `production/terraform.tfstate` |

A rede deve existir antes dos ambientes. Cada ambiente lê seus outputs via remote state; não cria
outra VPC. O bucket de state, a zona DNS e o certificado compartilhados não fazem parte do teardown
dos ambientes. Tfvars locais e credenciais nunca são versionados; exemplos estão em cada root.

## Desenvolvimento e validação

```bash
cp .env.example .env
# Defina uma senha local exclusiva.
docker compose --profile backend up --build -d --wait
# down preserva o volume do banco.
docker compose down
terraform fmt -check -recursive
# Em cada root, init -backend=false -lockfile=readonly, validate e terraform test.
```

`BACKEND_CONTEXT` pode selecionar outro checkout. `scripts/verify-mvp-local.py` testa bootstrap
idempotente, API, CORS, role limitada e diretório temporário sem root em containers descartáveis.
Os testes Terraform usam AWS simulado; não provisionam recursos nem comprovam permissões da conta.

- [Arquitetura](docs/arquitetura.md)
- [Bootstrap e deploy](docs/bootstrap-deploy.md)
- [Contrato com o backend](docs/integracao-backend.md)
- [Operação, backup e rollback](docs/operacao.md)
- [CI e IAM](docs/ci-iam.md)
- [Custos e capacidade](docs/custos.md)
- [Teste AWS anterior, histórico](docs/teste-aws-2026-12-09.md)
