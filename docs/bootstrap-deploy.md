# Bootstrap e deploy — preparado, não executado

Requisitos: conta/SSO/roles autorizadas, região e duas AZs escolhidas, orçamento positivo, Terraform
1.17.1, AWS CLI v2 e domínio para servir HTTPS.
Confira primeiro conta, região e tags em conta-aws.md; preencha expected_account_id com o ID
retornado pelo STS e confirme as tags permitidas pela organização. A integração de aplicação depende da entrega do
backend, conforme integracao-backend.md. Comandos de apply abaixo criam recursos pagos quando
executados futuramente pelo operador; a execução real do teste em 09/12/2026 está registrada em teste-aws-2026-12-09.md.

Antes dos comandos reais, selecione o perfil autenticado no terminal:

```bash
export AWS_PROFILE=smartway
aws sts get-caller-identity
```

## Estado sem dependência circular

```bash
cd bootstrap
cp terraform.tfvars.example terraform.tfvars
# Edite região e bucket globalmente único.
terraform init
terraform plan -out=bootstrap.tfplan
terraform show bootstrap.tfplan
terraform apply bootstrap.tfplan
# Só depois de existir o bucket:
cp backend.tf.example backend.tf
cp backend.hcl.example backend.tfbackend
# Edite bucket/região do backend remoto.
terraform init -migrate-state -backend-config=backend.tfbackend
terraform state list
```

Confirme objeto remoto e versionamento; proteja o backup local antes de removê-lo. Não versionar
state, .env, tfvars, tfbackend ou planos. Bucket com prevent_destroy, SSE-S3, bloqueio público e
política TLS. Locking nativo S3; acesso aos prefixes e .tflock restrito por IAM.

## Fundação por ambiente

```bash
cd environments/develop
cp backend.hcl.example backend.tfbackend
cp terraform.tfvars.example terraform.tfvars
# Edite região, AZs, orçamento, alerta e nome único do snapshot final.
# Mantenha enable_application=false e enable_ci=false.
terraform init -backend-config=backend.tfbackend
terraform plan -out=foundation.tfplan
terraform show foundation.tfplan
terraform apply foundation.tfplan
```

O bloco acima parte da raiz do repo antes do cd. Repita em production com state separado e as
proteções próprias. Fundação cria rede/endpoints, ECR, RDS privado, contêiner vazio de segredo e
operação. Nenhuma aplicação é necessária nessa fase. Há cobrança mesmo sem serviço ativo.

## Integração da aplicação, quando entregue

1. A equipe do backend constrói/publica a primeira imagem no ECR e fornece seu digest, sem latest.
   Este repositório não contém o Dockerfile nem o pipeline de build do backend.
2. Do root, inicialize uma única vez o segredo vazio, sem imprimir a senha:
   `python3 scripts/provision-app-secret.py "$(terraform -chdir=environments/develop output -raw app_secret_arn)"`.
   A credencial owner é gerenciada pelo RDS. Rotação exige procedimento coordenado, não nova
   execução indiscriminada do script inicial.
3. Informe domínio e certificado ACM validado na região do ALB, ou configure a criação por ACM e
   validação DNS. Route 53 é opcional; com DNS externo os registros devem ser publicados manualmente.
   Sem domínio/certificado não habilitar a aplicação; não há listener HTTP público.
4. Forneça comando/entrypoint reais da migração, sua configuração não secreta e o digest. A imagem
   precisa suportar o contrato documentado. Defina enable_application=true, start_service=false,
   revise/aplique plano para criar definições e serviço parado.
5. Do root, execute `./scripts/migrate-current.sh develop`. Exija exit code zero e confira logs
   privados. Essa tarefa deve migrar o schema real e criar/conferir a role limitada da aplicação.
   Não torne o RDS público para migrar e não carregue seed de demonstração.
6. Só depois defina start_service=true, gere/revise/aplique novo plano e execute
   `python3 scripts/verify-service.py environments/develop`. Autoscaling elevará o mínimo de tarefas.
7. Configure OIDC/Environments/policy da conta e habilite CI. Rollouts de imagem podem então usar
   plan.yml e apply.yml; mudanças de rede/IAM/configuração da migração exigem provisionamento em etapas.

Produção deve receber a mesma imagem já testada em develop, por digest. O mecanismo de
publicação/promoção será definido no projeto do backend; não está implementado neste repositório.
O apply executa migração controlada antes de aplicar o plano salvo; não promete rollback de DDL.

## Develop temporário com SQL na inicialização — 09/12/2026

O usuário autorizou manter o comportamento atual do backend e adiar migrações e separação do
seed. Esse modo é explícito e exclusivo do root develop; production mantém seu fluxo padrão.
O Java, as configurações e os SQLs do backend não são alterados. O ajuste de execução fica no seu Dockerfile.

- `database_initialization="startup"`, `desired_count=1`, `max_count=1`.
- `image_digest` referencia a imagem do backend empacotada para Fargate.
- `database_bootstrap_image_digest` referencia o cliente PostgreSQL com o script de criação da role.
- O Dockerfile do backend declara `/app/tmp` como VOLUME, com UID 10001 e modo 0700,
  para que o bind volume do Fargate respeite as permissões do usuário sem root.
  A mesma imagem construída pela CI é usada no deploy, sem Dockerfile adicional de runtime.
- `docker/database-bootstrap` copia o bundle RDS da mesma imagem e executa somente o bootstrap da
  role `smartway_app`, com senha injetada pelo Secrets Manager. A tarefa usa owner; a API não.
  Se a role já existir, valida seus atributos e testa a senha atual, sem redefini-la.
- Banco privado e conexões `verify-full` permanecem obrigatórios. Os SQLs de schema/demo ficam
  sob responsabilidade do startup da API, conforme decisão explícita.

Ordem de operação no perfil/conta autorizados:

1. Publicar as duas imagens e conferir seus digests no ECR.
2. Inicializar o segredo vazio com `scripts/provision-app-secret.py`; o script recusa sobrescrever.
3. Configurar domínio, certificado e `start_service=false`; revisar/aplicar o plano parado.
4. Executar `AWS_PROFILE=smartway AWS_REGION=us-east-1 bash scripts/bootstrap-database.sh develop`.
   Exigir exit code zero. A segunda execução local do bootstrap foi validada sem duplicar a role.
5. Definir `start_service=true`, revisar/aplicar o plano de ativação e executar
   `scripts/verify-service.py environments/develop` com o mesmo perfil/região.

Endereços definidos: `https://smartway-develop.devopsenac.com` e, quando o ambiente production for
implantado, `https://smartway.devopsenac.com`. Develop usa o certificado wildcard já emitido na
conta em us-east-1 e cria somente seu próprio registro DNS.

Teste local do modo startup: bootstrap executado duas vezes; role sem SUPERUSER/CREATEDB/CREATEROLE;
nenhuma tabela criada pelo bootstrap; API criou as quatro tabelas e o seed com smartway_app;
readiness UP e POST 201; volume temporário gravável pelo UID 10001 com filesystem somente leitura.
Os testes Terraform usam fixtures explícitas para não herdar o .tfvars.json do deploy real.
