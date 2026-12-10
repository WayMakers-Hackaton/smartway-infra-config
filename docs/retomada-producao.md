# Deploy de develop e produção — 10/12/2026

O develop de 09/12 não foi destruído. A implantação de 10/12 preserva seu banco, credenciais e
VPC. Antes de qualquer apply, revisar um plano novo: não reutilizar os planos antigos da preparação.
O cliente confirmado é Flutter nativo, sem site ou Flutter Web; a configuração de CORS local não
bloqueia esse uso. A API permanece pública, sem autenticação, conforme a decisão do projeto.

Na execução de 10/12, a AWS negou `wafv2:CreateWebACL` para o operador. Develop foi atualizado e
validado; produção recebeu fundação, imagens promovidas, ALB/HTTPS/DNS, serviço parado e bootstrap
privado validado. O usuário autorizou explicitamente ativar o MVP sem WAF (opção 2): os inputs
locais de produção usam `enable_waf=false` e `start_service=true`. A ativação só é considerada
concluída após estabilização do ECS e aceite HTTPS. Ambos passaram: consulte o
[recibo da implantação concluída](deploy-2026-12-10.md).

## Estado e pré-requisitos

Conta `794196173640`, perfil `smartway`, região `us-east-1`. URLs:

- Develop: `https://smartway-develop.devopsenac.com`
- Produção: `https://smartway.devopsenac.com`

O certificado existente e a zona `Z05344512HXCGR0U0YRAP` são reutilizados. O bucket versionado
`smartway-tfstate-794196173640-us-east-1` deve ser preservado; não recriar o bootstrap.
Terraform 1.17.1, provider AWS 6.25.0, AWS CLI, Docker/Buildx, Python 3 e jq são necessários.
Os arquivos locais `terraform.tfvars.json`, `backend.tfbackend`, states e planos não entram no Git.

A atualização do backend usa Spring Boot 4.0.10, Springdoc 3.0.3 e Jackson 3. Os cinco testes Java
e a integração real com PostgreSQL passaram. As novas imagens da API e do bootstrap mínimo
passaram no scan sem HIGH/CRITICAL. O relatório `security-scan-2026-12-10.json` é histórico da
imagem anterior; não representa as novas imagens. Cada nova publicação deve repetir o scan.

Orçamento e notificações continuam opcionais/desativados no MVP. SNS exige permissão e
confirmação de email; alarmes sem SNS não enviam notificações externas. O deploy desta sessão é
local; CD/OIDC exige a configuração separada descrita em `ci-iam.md`.

## 1. Conferir a conta e inicializar os roots

Execute na raiz de `smartway-infra-config`:

```bash
export AWS_PROFILE=smartway
export AWS_REGION=us-east-1
aws sts get-caller-identity --query Account --output text
# Exigir 794196173640.
terraform version
terraform fmt -check -recursive
```

Inicialize cada root com seu próprio arquivo de backend:

```bash
terraform -chdir=environments/shared-network init -input=false -lockfile=readonly -backend-config=backend.tfbackend
terraform -chdir=environments/develop init -input=false -lockfile=readonly -backend-config=backend.tfbackend
terraform -chdir=environments/production init -input=false -lockfile=readonly -backend-config=backend.tfbackend
```

Em ambientes existentes, preservar os digests e as opções de aplicação/serviço. Definir
`enable_application=false` em um ambiente ativo planeja remover seus recursos de aplicação.
As opções `enable_application=false`, `start_service=false` e digests nulos são somente o ponto
de partida de um ambiente novo. Manter `deletion_protection=true`, `skip_final_snapshot=false`,
`force_delete_images=false` e um identificador de snapshot final único.

## 2. Rede compartilhada já adotada

A VPC `vpc-0d8382d332b45baa2` foi transferida para `shared-network/terraform.tfstate` sem
recriação. Seus 22 recursos de rede foram preservados; os 11 recursos de segurança exclusivos de
develop passaram de `module.network` para `module.security` no próprio state develop.
Não repetir essa transferência nem importar a mesma VPC em outro state.

Na conta atual, manter `network_name="smartway-develop"` e `endpoint_az_count=2` nos inputs locais
da rede. O nome físico preserva o SG existente dos endpoints; os dois ambientes usam os mesmos
endpoints em duas AZs. Os defaults do módulo permitem outro prefixo e uma AZ para uma conta nova;
o exemplo deste projeto preserva os valores da VPC adotada.

```bash
terraform -chdir=environments/shared-network plan -out=shared.tfplan
terraform -chdir=environments/shared-network show shared.tfplan
# Aplicar somente se as alterações forem desejadas; recusar recriação da VPC/subnets/SG.
terraform -chdir=environments/shared-network apply shared.tfplan
```

## 3. Fundação de um ambiente novo

Esta etapa não reinicializa o banco de develop. Em um ambiente novo, comece com aplicação e
serviço desativados. A fundação cria banco privado/criptografado, SGs, ECR, segredo app e alarme.

```bash
DEPLOY_ENV=production
python3 scripts/prepare-app-secret.py "$DEPLOY_ENV"
terraform -chdir="environments/$DEPLOY_ENV" plan -out=foundation.tfplan
terraform -chdir="environments/$DEPLOY_ENV" show foundation.tfplan
terraform -chdir="environments/$DEPLOY_ENV" apply foundation.tfplan
python3 scripts/prepare-app-secret.py "$DEPLOY_ENV" --initialize
python3 scripts/verify-foundation.py "environments/$DEPLOY_ENV" --expected-account-id 794196173640
```

O helper preserva segredos existentes e inicializa somente segredo sem versão, sem imprimir a
senha. O banco novo de produção é separado do develop; não restaurar o snapshot de develop nele
sem uma decisão explícita sobre os dados. O snapshot manual anterior à atualização de develop é
`smartway-develop-before-prod-20261210-1`.

## 4. Publicar e aceitar develop

```bash
bash scripts/publish-images.sh develop
```

O publicador constrói/testa/escaneia as duas imagens antes do push e grava os digests nos inputs
locais, com `enable_application=true` e `start_service=false`. Para atualizar um develop já
inicializado, voltar `start_service=true` nos inputs antes de gerar o plano. Não aplicar uma
parada intermediária por engano. Em um ambiente novo, manter parado até executar o bootstrap.

```bash
DEPLOY_ENV=develop
terraform -chdir="environments/$DEPLOY_ENV" plan -out=deploy.tfplan
terraform -chdir="environments/$DEPLOY_ENV" show deploy.tfplan
# Aceitar substituição de task definitions; investigar qualquer exclusão de banco/rede/SG.
terraform -chdir="environments/$DEPLOY_ENV" apply deploy.tfplan
bash scripts/bootstrap-database.sh "$DEPLOY_ENV"
# Se era um ambiente novo/parado, definir start_service=true e revisar/aplicar outro plano agora.
python3 scripts/verify-service.py "environments/$DEPLOY_ENV"
python3 scripts/smoke-api.py https://smartway-develop.devopsenac.com
```

O bootstrap privado cria/valida somente `smartway_app`, sem SUPERUSER/CREATEDB/CREATEROLE, e testa
a senha; não altera schema nem seed. A role existente não tem sua senha redefinida.
`verify-service.py` aguarda estabilização e exige a task definition esperada, evitando aceitar
um rollback automático como sucesso da nova versão.

## 5. Promover os mesmos artefatos e ativar produção

Depois de aceitar develop e de a fundação de produção existir:

```bash
bash scripts/promote-images.sh
terraform -chdir=environments/production plan -out=stopped.tfplan
terraform -chdir=environments/production show stopped.tfplan
terraform -chdir=environments/production apply stopped.tfplan
bash scripts/bootstrap-database.sh production
```

A promoção copia API e bootstrap do ECR develop para production sem rebuild, verifica os dois
digests e grava os inputs com serviço parado. O primeiro apply inclui ALB/TLS, ECS e WAF de
produção. Exigir sucesso do bootstrap antes de ativar a primeira tarefa da API.

Defina `start_service=true` somente nos inputs locais de produção e gere outro plano:

```bash
terraform -chdir=environments/production plan -out=start.tfplan
terraform -chdir=environments/production show start.tfplan
terraform -chdir=environments/production apply start.tfplan
python3 scripts/verify-service.py environments/production
python3 scripts/verify-foundation.py environments/production --expected-account-id 794196173640
python3 scripts/smoke-api.py https://smartway.devopsenac.com
```

Conferir targets saudáveis, digests esperados, banco privado/criptografado, backups de sete dias,
proteção de exclusão, credenciais isoladas e associação do WAF. `smoke-api.py` usa somente leituras
por padrão; `--write-test` grava uma observação real e deve ser usado conscientemente.

## Operação e limites

O Flutter usa a URL HTTPS do ambiente, adicionando `/api` nos endpoints de negócio. Não precisa
receber credenciais AWS ou do banco. Schema/seed continuam no startup, idempotentes para a versão
atual, com uma única tarefa por ambiente. Rollouts param a tarefa antiga antes da nova, aceitando
uma breve indisponibilidade. `start_service=false` força mínimo e máximo do autoscaling a zero.

MVP usa RDS Single-AZ e não oferece HA. Restore de snapshot/PITR, carga e failover ainda precisam
ser ensaiados. Evoluções: migrations separadas, autenticação/autorização, alertas e CD/OIDC.
Não executar teardown ao final da sessão: os dois ambientes devem permanecer funcionando.
