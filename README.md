# SmartWay · infraestrutura AWS

Infraestrutura da API SmartWay com Terraform, deploy automático pelo GitHub Actions
e ambientes de desenvolvimento e produção isolados na mesma VPC.

[![Fluxograma SmartWay: APKs por ambiente e deploy automático na AWS](docs/images/arquitetura-smartway.png)](docs/images/arquitetura-smartway.svg)

[Ampliar o fluxograma em SVG](docs/images/arquitetura-smartway.svg) ·
[Entender a arquitetura](docs/arquitetura.md)

## Ambientes e entrega

| Branch | API | Deploy do backend | APK do frontend |
| --- | --- | --- | --- |
| `develop` | `https://smartway-develop.devopsenac.com/api` | Automático após testes e scan | API de desenvolvimento |
| `main` | `https://smartway.devopsenac.com/api` | Automático após testes e scan | API de produção |

Os gatilhos da tabela pertencem aos repositórios de backend e frontend. Aqui, a CI de
infraestrutura valida o Terraform; mudanças de fundação passam por um plano próprio.
O merge de um PR gera um push na branch de destino e inicia o fluxo correspondente.
PRs e features do backend executam as verificações sem deploy em produção.
Os APKs são arquivos de instalação Android distribuídos pelos Artifacts do Actions;
tags de versão do frontend também publicam uma Release. A AWS hospeda a API e o banco.

O deploy usa a imagem aprovada pelo scan, publicada no ECR por digest imutável.
A CI autentica na AWS por OIDC, revisa o plano Terraform e atualiza somente a imagem
e a revisão do serviço. Depois do rollout, confere a revisão esperada do ECS e a API por HTTPS.
Banco, rede, IAM e demais configurações exigem uma operação própria.

## Repositórios

| Repositório | Responsabilidade |
| --- | --- |
| [smartway-infra-config](https://github.com/WayMakers-Hackaton/smartway-infra-config) | Terraform, actions de deploy e scripts de operação |
| [smartway-backend](https://github.com/WayMakers-Hackaton/smartway-backend) | API Java, regras de negócio e inicialização do schema |
| [smartway-frontend](https://github.com/WayMakers-Hackaton/smartway-frontend) | Aplicativo Flutter e geração dos APKs |

## Estrutura da infraestrutura

| Diretório | Responsabilidade | Chave do state |
| --- | --- | --- |
| `bootstrap/` | Bucket protegido para states e planos | `bootstrap/terraform.tfstate` |
| `bootstrap/ci-develop/` | Role OIDC de deploy em desenvolvimento | `ci-develop/terraform.tfstate` |
| `bootstrap/ci-production/` | Role OIDC de deploy em produção | `ci-production/terraform.tfstate` |
| `environments/shared-network/` | VPC, subnets e endpoints compartilhados | `shared-network/terraform.tfstate` |
| `environments/develop/` | Recursos exclusivos de desenvolvimento | `develop/terraform.tfstate` |
| `environments/production/` | Recursos exclusivos de produção | `production/terraform.tfstate` |
| `modules/` | Componentes reutilizáveis do Terraform | Definido pelo root consumidor |
| `scripts/` | Publicação, validação e operação | — |

A rede deve existir antes dos ambientes. Cada ambiente lê seus outputs pelo remote state.
Os exemplos de configuração ficam em cada root; credenciais, inputs locais, states e planos
permanecem fora do Git.

## Executar localmente

Requer Docker com Compose e o checkout do backend ao lado deste repositório.

```bash
cp .env.example .env
# Defina DB_PASSWORD no .env antes de subir os containers.
docker compose --profile backend up --build -d --wait
```

A API local responde em `http://localhost:8080/api` e o PostgreSQL fica acessível
somente pelo loopback da máquina. `BACKEND_CONTEXT` permite escolher outro checkout
do backend. Para parar preservando os dados locais:

```bash
docker compose down
```

## Validar alterações

Requer Terraform **1.17.1** e Python 3. Operações reais na conta também usam AWS CLI,
Docker e `jq`.

```bash
terraform fmt -check -recursive
python3 -m unittest discover -s tests -p 'test_*.py'

# Exemplo sem backend remoto nem criação de recursos AWS:
terraform -chdir=environments/production init -backend=false -lockfile=readonly
terraform -chdir=environments/production validate
terraform -chdir=environments/production test
```

A CI valida os scripts e todos os roots, com testes de plano usando AWS simulado.
Os testes não substituem a verificação de permissões e do serviço após um deploy real.

## Operar um ambiente existente

O fluxo habitual de entrega fica nas pipelines do backend. Para mudanças de infraestrutura,
use o root do ambiente, o backend remoto e os inputs locais atualizados:

```bash
terraform -chdir=environments/production init -lockfile=readonly -backend-config=backend.tfbackend
terraform -chdir=environments/production plan -out=review.tfplan
# Revise as alterações antes de aplicar o mesmo plano salvo.
terraform -chdir=environments/production apply review.tfplan
python3 scripts/verify-service.py environments/production
python3 scripts/smoke-api.py https://smartway.devopsenac.com
```

Após um deploy da CI, sincronize o digest nos inputs locais antes de gerar outro plano.
O verificador HTTP usa somente leituras por padrão. Roles de CI, rede compartilhada e bucket
de state têm roots separados, mantidos pelo operador.

## Limites do MVP

- Uma tarefa ECS e RDS Single-AZ por ambiente; o rollout pode causar breve indisponibilidade.
- API pública sem autenticação; aplicativos Android nativos não dependem de CORS.
- Banco privado e criptografado, backups de sete dias e proteção contra exclusão.
- WAF disponível no Terraform e desativado na configuração atual.
- Alarmes sem canal SNS habilitado não enviam notificações externas.

Os detalhes de rede, segurança, dados e recuperação estão em [Arquitetura](docs/arquitetura.md).
