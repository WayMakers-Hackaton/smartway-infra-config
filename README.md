# SmartWay — infraestrutura do MVP

Terraform, Docker e operação da API. Código de negócio, schema e seed pertencem ao repositório
`../smartway-backend`. Na implantação de 10/12, o runtime Java foi atualizado para corrigir os
achados de segurança; schema, seed e regras de negócio foram preservados.

O MVP usa **uma VPC compartilhada** em `us-east-1`. Develop e produção têm banco, credenciais,
security groups, ECR, ECS e ALB próprios. Produção começa com uma tarefa e RDS Single-AZ:
não oferece alta disponibilidade. O modo `ha` fica preparado para uma evolução posterior.

A API continua pública e sem login por decisão do projeto. `schema.sql` e `data.sql` continuam
executados na inicialização; esse modo exige uma única tarefa e não inclui separação de seed.

Nesta conta, produção usa `enable_waf=false` temporariamente, com autorização explícita em 10/12
após a AWS negar `wafv2:CreateWebACL`. HTTPS, banco privado e proteções de exclusão permanecem.
O padrão do código continua habilitando WAF para futuras implantações.

## Retomar o deploy

Os dois ambientes foram ativados e validados em 10/12: consulte o [recibo da implantação](docs/deploy-2026-12-10.md).

Siga [o roteiro de retomada](docs/retomada-producao.md), incluindo pendências, comandos e validações.
O relatório [de segurança anterior](docs/security-scan-2026-12-10.json) registra 33 achados na
versão antiga. A nova API usa Spring Boot 4.0.10/Jackson 3; o bootstrap usa somente o cliente
PostgreSQL em Alpine. Ambas as novas imagens passaram sem HIGH/CRITICAL, com integração local
real ao PostgreSQL. O publicador e a CI continuam bloqueando esses achados.
Os digests e hashes de origem aprovados estão no [novo relatório](docs/security-scan-approved-2026-12-10.json).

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
- [Pipelines de CI e deploy develop](docs/pipelines.md)
- [Custos e capacidade](docs/custos.md)
- [Teste AWS anterior, histórico](docs/teste-aws-2026-12-09.md)
