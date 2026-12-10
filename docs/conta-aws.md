# Conta AWS e convenções do projeto de referência

Análise em 09/12/2026 do projeto local `/home/gabriel/Aulas DevOps/gitops-lojaapp/loja-config/`.
O projeto foi consultado somente para leitura, sem alterar sua infraestrutura ou arquivos.

## Evidências encontradas

- Região encontrada no projeto de referência: `us-east-1`. São Paulo (`sa-east-1`) foi a preferência inicial. Após a negação da SCP, o usuário
  autorizou o teste de develop em `us-east-1`; a região de production será confirmada posteriormente.
- Tags do provider de referência: Owner=Alunos, ManagedBy=Terraform, Environment=dev e
  Project=loja-gitops. O backup histórico confirma essas tags nos recursos daquele projeto.
- A documentação do laboratório menciona uma SCP limitando instâncias EC2 a t3.small.
  Isso não confirma permissões para Fargate, RDS, endpoints, IAM, S3 ou Budgets: são operações
  distintas, que precisam ser verificadas com a identidade atual e as políticas da organização.
- O backup de state contém IDs de mais de uma conta (por exemplo, owner de AMI e conta dos recursos).
  Não se escolheu uma conta de implantação com base nesses IDs; a identidade atual deve vir do STS.
- A tentativa inicial com o perfil default retornou InvalidClientTokenId. Após configuração do
  perfil smartway, STS confirmou a conta 794196173640. As consultas EC2/RDS em sa-east-1 receberam
  negação explícita da SCP p-os9ri0bx; as mesmas leituras em us-east-1 funcionaram.
  O usuário não possui acesso ao documento dessa política; as regras completas continuam não verificadas.

## Aplicação no SmartWay

Todos os roots AWS, inclusive bootstrap, agora recebem:

| Configuração | Uso |
| --- | --- |
| expected_account_id | ID real de 12 dígitos, conferido por STS; provider allowed_account_ids impede outra conta |
| owner | Default Alunos, obtido da referência |
| tag_environment | Valor da tag Environment aceito pela conta; pode diferir do nome lógico |
| additional_tags | Outras tags exigidas pela conta |
| region | Bootstrap e teste develop usam us-east-1, conforme escolha posterior do usuário |

Tags padrão: Owner, ManagedBy=Terraform, Project=SmartWay, Environment e SmartWayEnvironment.
Project identifica o SmartWay, sem reutilizar a identificação loja-gitops. SmartWayEnvironment
mantém develop/production (shared no bucket comum), mesmo quando Environment precisa ser dev/prod.
Tags específicas dos recursos, como Name e Purpose, continuam presentes onde configuradas.

O exemplo de develop usa tag_environment=dev, valor observado no laboratório. O valor para
production precisa ser confirmado; não se presume que prod ou production seja permitido.
Budget usa a tag SmartWayEnvironment para evitar somar ao SmartWay os gastos do laboratório
que também possam usar Environment=dev. Ative SmartWayEnvironment para alocação no Billing.

Default tags são aplicadas aos recursos que suportam tags no provider. Algumas APIs não aceitam
tags na criação e recursos gerados por serviços têm regras próprias. Ter tags no plano não
comprova que a SCP permitirá todas as operações. Não desabilite controles da conta para contornar
uma negação; identifique a regra e combine a permissão/configuração com seu administrador.

## Preparar o primeiro teste real

1. Renove o acesso pelo método autorizado da conta e confirme qual perfil AWS CLI usar.
   Não copie credenciais de outro projeto nem coloque valores de credenciais em tfvars.
2. Do root, execute `python3 scripts/aws-preflight.py --profile smartway --region us-east-1`.
   O script faz somente leituras: identidade, AZs, opções de RDS e metadados de políticas quando
   a identidade tem acesso. AccessDenied nas políticas fica registrado como não verificado;
   consultar apenas policies anexadas diretamente à conta não revela toda a herança de SCPs.
3. Confira o Account retornado e passe-o a expected_account_id; rode novamente com
   `--expected-account-id SEU_ID_REAL`. A configuração do provider também restringirá a conta.
4. Preencha os arquivos locais ignorados pelo Git: bootstrap/terraform.tfvars e
   environments/develop/terraform.tfvars, a partir dos .example. Escolha bucket único, duas AZs
   realmente disponíveis, limite mensal e destinatário. Mantenha enable_application=false,
   start_service=false e enable_ci=false no primeiro teste. Production fica para uma etapa posterior.
5. Gere/revise primeiro o plano do bootstrap. O comando de revisão abaixo resume ações, conta e
   tags sem imprimir corpos completos ou segredos:

   `python3 scripts/review-initial-plan.py bootstrap /CAMINHO/ABSOLUTO/bootstrap.tfplan`

   Esse revisor bloqueia alterações/exclusões de recursos existentes no teste inicial e confere
   tags dos recursos que suportam tags_all. Consulte também terraform show localmente para revisar
   todos os detalhes. A conta é efetivamente conferida pelo provider durante plan/apply.
6. Aplique o plano revisado do bootstrap somente após conferir conta, escopo e custos. Depois
   migre seu state para S3 conforme bootstrap-deploy.md. Gere/revise o plano completo de develop
   e aplique-o somente com esse escopo aprovado. Nenhum desses applies foi executado nesta análise.

A fundação de develop inclui RDS, Secrets Manager e endpoints privados cobrados mesmo sem API.
AWS Budgets é alerta, não teto que interrompe a cobrança. Não se definiu um valor de orçamento
nem se prometeu compatibilidade com a SCP ainda não consultada.

## Evidência e limites

O perfil smartway está autenticado. O bootstrap S3 já foi aplicado; nenhum segredo foi lido e nenhum
state do loja-config foi importado no SmartWay. Os arquivos de referência e os repositórios de
frontend/backend foram preservados. O usuário autorizou usar us-east-1 no teste de develop após a restrição de sa-east-1.
A configuração de production continua pendente de definição regional/liberação.
Sucesso nas consultas em us-east-1 não comprova permissões para criar toda a fundação.
Para o teste curto de develop até sexta à noite, o Budget mensal ficou opcional/desativado,
conforme contexto fornecido pelo usuário. Custo estimado e encerramento em teste-aws-2026-12-09.md.

Fontes oficiais: [provider AWS](https://registry.terraform.io/providers/hashicorp/aws/6.25.0/docs),
[tag policies](https://docs.aws.amazon.com/organizations/latest/userguide/orgs_manage_policies_tag-policies.html),
[permissões para RDS e Secrets Manager](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/rds-secrets-manager.html).
