# Verificação após correção do escopo

Data: 08/12/2026, America/Sao_Paulo. Escopo entregue: somente infraestrutura.

- Terraform e Compose foram promovidos à raiz do repositório smartway-infra-config;
  os workflows de infraestrutura agora ficam no .github/workflows desse próprio repositório.
- Os scaffolds de backend/mobile criados por engano foram retirados do repositório e preservados
  em backup temporário: /tmp/smartway-scaffold-fora-do-escopo-20261208-233932.
- Os repositórios irmãos smartway-backend e smartway-frontend não foram alterados; git status
  permaneceu sem modificações em ambos. Nenhum commit ou remoto foi criado.
- docker compose config --quiet passou. PostgreSQL 17.7 foi iniciado isoladamente em um projeto
  temporário, ficou healthy e respondeu uma consulta SQL. Nenhuma aplicação foi iniciada.
- Backend local é opt-in (--profile backend); não se exige Dockerfile/API prontos para subir o banco.
- Terraform fmt -check -recursive passou. Python/YAML e bash foram conferidos; actionlint sem erros.
- A validação Terraform e o teste plan-only foram repetidos após a movimentação; veja resultados
  registrados abaixo.

## Resultados Terraform

Bootstrap, develop e production passaram em terraform validate após a correção.
Develop passou também em terraform test: 1 teste plan-only com AWS simulado, zero falhas.
Os lockfiles foram preservados; nenhuma chamada de provisionamento à AWS foi feita.

## Limites e pendências reais

Não há API, cliente Flutter, schema, seed ou testes de aplicação entregues neste repositório.
Os resultados da execução anterior com scaffolds fora do escopo não validam o backend/frontend
reais e não são apresentados como integração concluída.

Faltam a imagem e o Dockerfile do backend, o health check combinado, a migração executável com
provisionamento da role limitada e o SQL de demonstração aprovado. O Terraform bloqueia a
ativação da aplicação se migration_command não tiver sido informado. Veja integracao-backend.md.

Não foram executados plan contra conta AWS, terraform apply, deploy, publicação de imagem,
envio de email, teste de SNS, failover ou restauração RDS. Providers foram validados localmente;
o teste Terraform usa mocks e command=plan, sem recursos reais. Configuração de conta/região,
domínio, orçamento, OIDC, roles/policy e proteções GitHub permanecem dependências externas.

O projeto Docker de verificação foi smartway-infra-scope-check. Seus recursos temporários são
removidos após os testes; nenhum volume preexistente do usuário foi removido.

## Nomes dos ambientes — 09/12/2026

Os ambientes definidos são develop e production. Diretórios, exemplos de state S3, validações,
scripts, workflows, subjects OIDC e documentação usam esses nomes. Nenhum state remoto foi alterado.
A variável opcional do pipeline é AUTO_DEPLOY_DEVELOP.

Após a renomeação: fmt passou, develop/production passaram em validate, o teste plan-only de
develop passou (1 teste, zero falhas) e actionlint aprovou os workflows.

## Preparação para a conta do laboratório — 09/12/2026

Referência loja-config consultada somente para leitura. Exemplos usam us-east-1; Owner=Alunos
foi adicionado aos três roots, inclusive bootstrap. O provider exige expected_account_id e
restringe allowed_account_ids. Environment pode ser ajustada à política da conta sem renomear os
ambientes develop/production; SmartWayEnvironment identifica o ambiente do projeto no budget.

Após esses ajustes: os três roots passaram em validate, fmt passou e terraform test passou com
3 testes plan-only: fundação sem aplicação, rejeição de conta malformada e rejeição de production
no state de develop. O revisor local de planos foi exercitado com quatro fixtures: criação válida
aceita; Owner ausente, RDS público e destruição rejeitados. Essas fixtures não são planos reais AWS.
Python, YAML, bash e links da documentação foram conferidos. O binário temporário actionlint usado
anteriormente não estava mais disponível; os workflows não foram alterados nesta etapa.

STS/GetCallerIdentity e consulta de tags reais falharam no perfil default com InvalidClientTokenId.
Nenhuma credencial foi exibida, nenhum segredo foi consultado, nenhum plano real foi gerado e
nenhum apply foi executado. A conclusão do teste depende de renovar o acesso, conferir a conta e
as regras efetivas e informar orçamento/destinatário do ambiente de teste. Detalhes em conta-aws.md.

## Região escolhida — 09/12/2026

A região de destino do SmartWay passou a ser sa-east-1 (São Paulo), por escolha do usuário.
Os exemplos de bootstrap, develop e production e o default de aws-preflight.py foram ajustados.
A menção a us-east-1 na referência histórica e nas fixtures simuladas não define a região real.
Nenhum recurso AWS ou configuração de credenciais local foi alterado nesta atualização.

## Autenticação confirmada e restrição regional — 09/12/2026

GetCallerIdentity funcionou com o perfil smartway, na conta 794196173640. Em sa-east-1,
ec2:DescribeAvailabilityZones, ec2:DescribeVpcEndpointServices e
rds:DescribeOrderableDBInstanceOptions receberam explicit deny da SCP p-os9ri0bx.
As consultas de AZs e opções de RDS funcionaram em us-east-1; a comparação indica restrição regional.
DescribePolicy/ListPoliciesForTarget não foram autorizados, portanto a política completa não foi lida.
A consulta de tag policy efetiva não retornou regras, o que não comprova ausência de restrições em SCPs.
Nenhuma configuração de região ou credenciais foi alterada e nenhum apply foi executado.

## Primeiro apply real e teste temporário — 09/12/2026

Bootstrap: apply concluído com 6 recursos adicionados, zero alterações/exclusões.
State migrado para S3 com use_lockfile e backup local anterior à migração. APIs confirmaram
AES256, versionamento e quatro bloqueios públicos. Após declarar o bloqueio SSE-C já aplicado
pela AWS por padrão, o plan de conferência retornou No changes.

Develop: o plano inicial tinha 41 criações. O primeiro apply criou a fundação, mas a criação do
tópico SNS foi recusada por falta de permissão IAM. Para o teste sem destinatário, SNS ficou
opcional e desativado; nenhuma permissão IAM foi alterada. O segundo plano criou apenas o alarme
CloudWatch e o apply concluiu com sucesso. O state final tem 40 recursos Terraform, incluindo
terraform_data; o plan final retornou No changes. Aplicação, CI e Budget mensal ficaram desativados.

O verificador por APIs confirmou RDS available/privado/criptografado, PostgreSQL 17.12, Single-AZ,
backups de sete dias, entrada TCP 5432 somente do SG do backend, cinco endpoints disponíveis
(oito associações de interface endpoint/AZ), ECR imutável e alarme CloudWatch com dimensão
DBInstanceIdentifier=smartway-develop. A dimensão usa o identifier do RDS, pois o id do provider
é o identificador interno db-*. O alarme não tem ações SNS. Não foram lidas senhas nem executados
SQL, migrações, teste de aplicação, restauração ou failover.

Fmt e validate de develop/production passaram; cinco testes plan-only com mocks passaram,
incluindo develop sem Budget e sem SNS. Production exige ambos habilitados.
Custos foram consultados por AWS Price List; premissas e encerramento manual na sexta estão em
teste-aws-2026-12-09.md. Nenhum desligamento automático foi agendado.
