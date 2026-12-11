# IAM e CI/CD da infraestrutura

A implantação atual de CI/deploy develop usa a action privada e o root separado descritos em
[pipelines.md](pipelines.md). As seções abaixo descrevem também os workflows manuais e a evolução
futura de plan/apply por Environment; não concedem acesso de produção à role develop.

O deploy automático de produção usa um Environment e uma role separados, gerenciados em
`bootstrap/ci-production`, conforme [production-ci.md](production-ci.md). Essa configuração
não concede permissões de produção à role develop nem poderes de provisionamento à CI.

Workflows deste repo: validate.yml, plan.yml e apply.yml. Não existem workflows de build do
backend ou frontend aqui. Plan/deploy só funcionam após entrega das imagens e bootstrap do banco (ou migração no modo futuro).

Validate roda fmt, init sem backend, validate e o teste plan-only com AWS simulado; PRs externos
não recebem OIDC nem segredos. Não há pull_request_target. Plan/apply usam workflow_dispatch
somente em main, estados por ambiente, concurrency e autenticação AWS OIDC.

Planos binários e texto ficam em S3 privado com SSE-S3 e expiração após 7 dias, não em artifacts
públicos. A summary registra key/commit/checksum. Revise o texto privado e informe key/checksum no
apply; o workflow rejeita outro commit ou checksum divergente e aplica o mesmo plano salvo.
Somente um operador autorizado deve conseguir escrever nesse prefixo e aprovar o ambiente.

## Dependências de conta e GitHub

- Provider OIDC existente/importado para token.actions.githubusercontent.com, audience sts.amazonaws.com.
- infra_policy_arn de uma managed policy revisada pelo administrador na conta/região reais.
  Nenhum AdministratorAccess é anexado. A role não deve poder editar seu próprio trust/policies.
- publish_subjects/infra_subjects exatos, sem wildcard; Environments develop e production restritos a main e com revisão do plano antes do apply.
- Por Environment: AWS_REGION, STATE_BUCKET, AWS_INFRA_ROLE_ARN e TFVARS_JSON sem credenciais.
  TFVARS_JSON deve informar expected_account_id e as tags aceitas pela conta.
  A aplicação só deve estar habilitada nesses inputs após o bootstrap e a entrega do backend.
- AUTO_DEPLOY_DEVELOP só pode ser ativado após configurar revisão obrigatória em develop.
- OIDC AWS não concede acesso GitHub a outro repo. Futuro dispatch a partir do backend exige
  GitHub App/token fine-grained com Actions write somente neste repo; não foi criado token ou integração.

## Permissões delimitadas

O módulo ci prepara roles distintas de publicação e provisionamento. A role publisher, caso
habilitada para o pipeline futuro do backend, fica limitada ao ECR; o provider exige Resource *
para ecr:GetAuthorizationToken. promotion_source_arn permite leitura apenas no ECR fonte indicado.

A policy infra depende da conta/SCPs/permissions boundary e é externa: conceder operações dos
recursos deste root, limitadas por região, prefixos smartway-ENV e tags onde suportado; reads de
inventário estritamente necessários; S3 Get/Put do state e planos daquele ambiente e GetObject no state shared-network/terraform.tfstate (a rede tem dados compartilhados), Delete somente
para lockfiles; ECS RegisterTaskDefinition na família de migração, RunTask no cluster e Describe;
PassRole somente para roles de tarefa com iam:PassedToService=ecs-tasks.amazonaws.com. Não conceder
iam:*, ec2:* nem leitura direta de todos os segredos. Ações sem suporte a ARN precisam ser isoladas
em statements específicos com condições suportadas. IAM de CI deve ser mantido por administrador,
impedindo autoelevação da própria role. Bootstrap inicial não pode depender da role ainda inexistente.

Roles da aplicação e execução são separadas. API não recebe permissões AWS; execução API lê apenas
ECR/log group/segredo app; execução de migração também lê owner. Senhas não passam por Terraform.

Formato ilustrativo de subjects: repo:ORG/INFRA:environment:develop e
repo:ORG/INFRA:environment:production. Use o subject real, incluindo IDs imutáveis quando a conta
GitHub exigir; não inventar identificadores nem ampliar o trust para corrigir divergências.
Fonte: https://docs.github.com/en/actions/how-tos/secure-your-work/security-harden-deployments/oidc-in-aws

Os jobs de plan e apply usam o Environment correspondente (develop ou production). As regras
de revisão desse Environment se aplicam a ambos; antes de aprovar apply, confira o plano privado em S3.

## WAF de produção — permissão negada em 10/12/2026

O operador local recebeu `AccessDeniedException` em `wafv2:CreateWebACL`. Os demais recursos de
produção foram criados; o usuário autorizou explicitamente a ativação temporária do MVP sem WAF
(opção 2). Os inputs locais usam `enable_waf=false`; o padrão do código permanece `true`.
O bootstrap privado do banco passou e as imagens promovidas preservam os digests.

[waf-operator-policy.example.json](waf-operator-policy.example.json) é uma proposta para revisão
pelo administrador, limitada à WebACL `smartway-production-api`, ao ALB já criado e a `us-east-1`.
Ela não foi anexada a nenhuma identidade. Destina-se ao operador de Terraform, não à role da API.
Inclui o ciclo de vida da ACL e as permissões de integração do ALB; não concede administração IAM.
Policies, boundaries e SCPs da conta continuam sendo avaliadas pela AWS.

As ações e tipos de recurso foram conferidos na
[referência oficial de autorização do WAF V2](https://docs.aws.amazon.com/service-authorization/latest/reference/list_wafv2.html).
Para habilitar a proteção futuramente, liberar a permissão e definir `enable_waf=true`, preservando
`start_service=true` no ambiente já ativo. Gerar/revisar um plano novo, aplicar WAF/associação e
conferir a associação no ALB. Não é necessário reconstruir as imagens para essa mudança.

No teste temporário de develop, SNS:CreateTopic foi recusado pela policy IAM do usuário.
enable_notifications=false omite esse canal sem alterar permissões da conta. No modo production MVP, ambos podem ficar desativados enquanto valor, email e permissão estão pendentes; no modo ha são obrigatórios. Consulte teste-aws-2026-12-09.md.
