# smartway-infra-config

Repositório **somente de infraestrutura** do SmartWay. O backend e o frontend são projetos
independentes, ainda em desenvolvimento, nos diretórios irmãos `../smartway-backend` e
`../smartway-frontend`. Este repositório não implementa API, aplicativo, schema ou regras do produto.

```text
smartway-infra-config/
├── .github/workflows/       validação, plano autorizado e aplicação do plano revisado
├── bootstrap/              bucket S3 e migração inicial do estado
├── environments/
│   ├── develop/            state e configuração independentes
│   └── production/
├── modules/                rede, ECR, RDS, ECS/ALB, operação e IAM de CI
├── docker/                 imagem operacional para o bootstrap do usuário do banco
├── scripts/                operação local, segredo e tarefas privadas de migração
├── docs/                   arquitetura, deploy, operação, custos e verificações
├── compose.yaml
└── .env.example
```

## Desenvolvimento local disponível agora

Docker Engine e Compose v2 são necessários. O PostgreSQL funciona sem os projetos de aplicação:

```bash
cp .env.example .env
# Edite DB_PASSWORD com uma credencial exclusiva do ambiente local.
docker compose config --quiet
docker compose up -d --wait db
docker compose exec db psql -U smartway -d smartway
docker compose down
```

O volume do banco persiste após `down`. **Para apagar todos os dados locais**:
`./scripts/reset-local.sh --delete-local-data`. O script avisa e exige esse argumento explícito.

## Integração com o backend

O serviço `backend` está em um profile opcional e usa o Dockerfile do repositório irmão.
A versão `57dccc0` do backend passou nos testes com PostgreSQL e readiness.
O backend mantém `schema.sql` e `data.sql` na inicialização:

```bash
docker compose --profile backend up --build -d --wait
# Somente quando houver seed aprovado pela equipe do backend:
./scripts/demo.sh /caminho/para/seed-aprovado.sql
```

`BACKEND_CONTEXT` permite outro checkout; o default é `../smartway-backend`. O frontend roda fora
do Compose. Nenhum arquivo desses dois repositórios foi alterado na correção de escopo.

## Infraestrutura AWS preparada

Terraform 1.17.1, provider AWS 6.25.0, lockfiles por root; o teste de develop e o bootstrap usam us-east-1, conforme sua escolha após a restrição da conta.
O exemplo de production permanece em sa-east-1, pendente de definição/liberação para implantação.
Conta, AZs, domínio e orçamento precisam ser conferidos/preenchidos. Com enable_budget=true, informe budget_usd positivo; develop permite desativar o Budget no teste temporário.
Production mantém a exigência de orçamento e canal de notificação.
No teste temporário de develop, SNS ficou desativado pela falta de permissão SNS:CreateTopic;
o alarme do banco está criado no CloudWatch, sem envio externo.
O fluxo padrão exige imagem por digest, domínio HTTPS e migração controlada.
Por decisão do usuário, develop aceita temporariamente `database_initialization="startup"`: uma
única tarefa da API executa os SQLs atuais, depois de uma tarefa privada criar a role
`smartway_app` com CONNECT e USAGE/CREATE no schema public. A API não recebe a credencial owner.
Os endereços definidos são `smartway-develop.devopsenac.com` e `smartway.devopsenac.com` para produção.

```bash
terraform fmt -check -recursive
terraform -chdir=bootstrap init -backend=false
terraform -chdir=bootstrap validate
terraform -chdir=environments/develop init -backend=false
terraform -chdir=environments/develop validate
terraform -chdir=environments/develop test
terraform -chdir=environments/production init -backend=false
terraform -chdir=environments/production validate
```

Esses comandos não provisionam AWS; o teste usa provider simulado e apenas plan.
Ordem de implantação futura: estado S3 → fundação sem aplicação → imagem entregue pelo backend →
segredo/HTTPS → definições paradas → migração privada → ativação do serviço → CI autorizado.
Bootstrap e fundação de develop foram aplicados em us-east-1; o plan final retornou No changes.
O resultado e as instruções de encerramento manual do teste estão em
docs/teste-aws-2026-12-09.md. O deploy atual de develop usa as imagens publicadas no ECR;
veja a seção de inicialização temporária em [bootstrap e deploy](docs/bootstrap-deploy.md).

- [Teste temporário, custos e encerramento na sexta](docs/teste-aws-2026-12-09.md)
- [Conta AWS, tags e primeiro teste real](docs/conta-aws.md)
- [Arquitetura e responsabilidades](docs/arquitetura.md)
- [Integração pendente com o backend](docs/integracao-backend.md)
- [Bootstrap e deploy](docs/bootstrap-deploy.md)
- [IAM e CI/CD](docs/ci-iam.md)
- [Operação, backup e rollback](docs/operacao.md)
- [Custos por região](docs/custos.md)
- [Verificações do escopo corrigido](docs/verificacao.md)
