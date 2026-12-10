# Retomada da produção — preparação de 10/12/2026

Este é o roteiro para a próxima sessão. Não executar produção automaticamente: primeiro resolver
as pendências abaixo e revisar os planos. Os recursos temporários de develop serão removidos ao
final desta preparação; o resultado efetivo está em `encerramento-2026-12-10.md`.

## O que depende de você/equipe

1. **Backend: corrigir dependências Java.** O scanner encontrou 24 HIGH e 9 CRITICAL em bibliotecas
   embarcadas (Spring/Tomcat/Jackson/JDBC/Micrometer). Consulte `security-scan-2026-12-10.json`.
   Os achados não foram testados como exploração. Avaliar versões compatíveis, executar os testes
   e repetir o scan. Não foi alterado o pom.xml por sua restrição de escopo. A pipeline/publicação
   bloqueiam esses achados; não basta ignorar o erro para liberar produção.
2. **Front web:** informar a origem exata (protocolo, domínio e porta) para `frontend_origin`.
   Está preenchido `http://localhost:4200` para testes locais. Apps nativos não dependem de CORS.
3. **Orçamento/notificações:** definir valor mensal e email, se quiser habilitar. Não bloqueiam o
   MVP; ficam desativados inicialmente. `SNS:CreateTopic` foi negado no teste da conta. Sem SNS
   existem alarmes no CloudWatch, mas não há envio externo. Confirmar o email quando habilitado.
4. **Acesso GitHub:** a autenticação SSH funciona; a conta atual do `gh` não acessa os repositórios
   privados. Ajustar se for criar PR pelo CLI ou habilitar CD/OIDC. Build/test/scan não precisam
   de segredos AWS no GitHub. Deploy local está preparado; CD com roles ainda não foi ativado.

Já definidos: conta `794196173640`, perfil `smartway`, região `us-east-1`, mesma VPC para os dois
ambientes, domínio develop `smartway-develop.devopsenac.com`, produção `smartway.devopsenac.com`.
Certificado wildcard existente e zona `Z05344512HXCGR0U0YRAP` são reutilizados, não recriados.
A API será pública sem login, como autorizado. Não colocar dados sensíveis de usuários no MVP
sem implementar o controle de acesso adequado ao produto.

## Premissas e limites do MVP

Uma tarefa por ambiente, banco Single-AZ privado, backup automático de 7 dias, snapshot final,
TLS do navegador ao ALB e do app ao banco, segredo separado por ambiente e API sem credenciais
owner. Produção tem WAF com limite de requisições por IP e tamanho de corpo; sua criação ainda
precisa passar pelo primeiro apply real/permissões AWS. Não substitui autenticação.
O seed/schema atuais rodam com a API em todo startup. Por isso o modo startup impede duas tarefas;
a segurança do rollout com SQL depende da idempotência dos scripts atuais. Restore de snapshot,
failover, carga e a nova arquitetura compartilhada ainda não foram testados na AWS.

## 1. Conferir checkout, conta e entradas

Na raiz deste repositório:

```bash
export AWS_PROFILE=smartway
export AWS_REGION=us-east-1
aws sts get-caller-identity --query Account --output text
# Exigir 794196173640.
terraform version
```

Terraform 1.17.1 e provider 6.25.0 estão fixados. AWS CLI, Docker com Buildx, Python 3 e jq são
necessários. Os `terraform.tfvars.json` e `backend.tfbackend` locais foram preparados e ignorados
no Git. Em outro computador, copie os exemplos e preencha os mesmos valores. Em cada ambiente:
`enable_application=false`, `start_service=false`, digests nulos, `force_delete_images=false`,
proteção de exclusão ativa e nome **novo e único** para `final_snapshot_identifier`.
Nunca aplicar um plano antigo de antes do teardown.

O bucket `smartway-tfstate-794196173640-us-east-1` foi preservado. Não recriar o bootstrap se ele
já está no state. A zona DNS e o certificado também continuam existentes.

## 2. Subir a VPC compartilhada

```bash
terraform -chdir=environments/shared-network init -input=false -lockfile=readonly -backend-config=backend.tfbackend
terraform -chdir=environments/shared-network plan -out=shared.tfplan
terraform -chdir=environments/shared-network show shared.tfplan
terraform -chdir=environments/shared-network apply shared.tfplan
```

A VPC será `smartway-shared`, com duas AZs/subnets e endpoints em uma AZ no MVP. Develop e produção
usam essa mesma VPC; não importar IDs da VPC antiga, que foi destruída. Endpoints em uma AZ reduzem
custo e trazem dependência dessa AZ; `endpoint_az_count=2` é a evolução para redundância.

## 3. Fundação do ambiente

Repita a sequência para `develop` e depois `production`, usando seu próprio root. Exemplo:

```bash
DEPLOY_ENV=production
terraform -chdir="environments/$DEPLOY_ENV" init -input=false -lockfile=readonly -backend-config=backend.tfbackend
python3 scripts/prepare-app-secret.py "$DEPLOY_ENV"
terraform -chdir="environments/$DEPLOY_ENV" plan -out=foundation.tfplan
terraform -chdir="environments/$DEPLOY_ENV" show foundation.tfplan
terraform -chdir="environments/$DEPLOY_ENV" apply foundation.tfplan
python3 scripts/prepare-app-secret.py "$DEPLOY_ENV" --initialize
python3 scripts/verify-foundation.py "environments/$DEPLOY_ENV" --expected-account-id 794196173640
```

O helper restaura/importa somente o segredo app desse ambiente se estiver em exclusão pendente;
isso evita colisão do nome no Secrets Manager amanhã e preserva a senha. Só inicializa segredo
sem versão. Nunca imprime/lê o valor. Execute após a rede existir e o init do ambiente.
A nova instância começa vazia; o snapshot antigo fica disponível para recuperação separada.
Não restaure dados por conta própria sem decidir se a intenção é manter o demo antigo.

## 4. Imagens aprovadas e definições paradas

Primeiro corrigir as dependências do backend e passar build/test/scan. O Dockerfile atualizado
está no repositório irmão. Depois:

```bash
bash scripts/publish-images.sh "$DEPLOY_ENV"
terraform -chdir="environments/$DEPLOY_ENV" plan -out=stopped.tfplan
terraform -chdir="environments/$DEPLOY_ENV" show stopped.tfplan
terraform -chdir="environments/$DEPLOY_ENV" apply stopped.tfplan
AWS_REGION=us-east-1 bash scripts/bootstrap-database.sh "$DEPLOY_ENV"
```

O publicador verifica conta/repositório, constrói e escaneia as duas imagens antes do push, usa tags
únicas e grava digests no tfvars local, com `start_service=false`. O bootstrap privado cria a role
limitada e testa a senha; não cria schema nem seed. Exigir exit code zero.
Para promoção final, usar os mesmos artefatos já aprovados em develop; o helper de publicação
reconstrói imagens, portanto compare/registre os digests e não presuma que um rebuild é idêntico.

## 5. Ativação e aceite

Edite somente o tfvars local do ambiente: confira `frontend_origin` e defina `start_service=true`.

```bash
terraform -chdir="environments/$DEPLOY_ENV" plan -out=start.tfplan
terraform -chdir="environments/$DEPLOY_ENV" show start.tfplan
terraform -chdir="environments/$DEPLOY_ENV" apply start.tfplan
python3 scripts/verify-service.py "environments/$DEPLOY_ENV"
python3 scripts/smoke-api.py https://smartway.devopsenac.com
```

Para develop, use sua URL. `smoke-api.py --expected-origin ORIGEM` verifica CORS.
`--write-test` é opcional e **grava uma observação real**; só usar se esse dado de teste for desejado.
Conferir target saudável, task definition/digest esperados, logs, banco privado/criptografado,
segredos isolados e DNS/HTTPS. Não entregar a URL de produção antes desse aceite.

## Próximas evoluções

Separar migrations/seed, autenticação/autorização, corrigir dependências continuamente, habilitar
notificações/orçamento, ensaiar restauração e promover imagens por digest via CD/OIDC. `ha` exige
migrações controladas, 2+ tarefas, RDS Multi-AZ e alertas/orçamento; não habilitar apenas aumentando
réplicas enquanto o SQL roda no startup.

No modo startup, o rollout para a tarefa antiga antes de iniciar a nova (mínimo saudável 0%,
máximo 100%), evitando startups simultâneos e aceitando uma breve indisponibilidade no MVP.
