# Arquitetura SmartWay

O SmartWay combina um aplicativo Flutter nativo no Android, uma API Spring Boot e
PostgreSQL no Amazon RDS. Desenvolvimento e produção compartilham a rede base, mas
mantêm serviços, bancos, credenciais e controles de acesso separados.

![Arquitetura AWS e entrega do aplicativo SmartWay](images/arquitetura-smartway.png)

[Abrir o desenho em SVG](images/arquitetura-smartway.svg).

## Aplicativo e APIs

O frontend gera um APK assinado e versionado. O usuário baixa o artefato do GitHub Actions
e instala no Android; o aplicativo se comunica com a API por HTTPS.

| Origem do APK | Destino |
| --- | --- |
| `develop` e features | `https://smartway-develop.devopsenac.com/api` |
| `main` e tags de release | `https://smartway.devopsenac.com/api` |

A URL é definida na compilação. Nos APKs da CI, o Firebase Remote Config fica desativado
para preservar a seleção de ambiente. A assinatura fixa permite atualizar instalações
anteriores da CI. Artefatos ficam disponíveis por 30 dias; tags também geram GitHub Releases.

O aplicativo consulta destinos, rotas, trechos e observações pela API. As regras de avaliação,
o schema e os dados iniciais pertencem ao backend. Novas observações são acrescentadas ao
histórico no PostgreSQL.

## Rede compartilhada

A VPC fica em `us-east-1`, distribuída em duas zonas de disponibilidade. O root
`environments/shared-network` gerencia as subnets e os endpoints; os ambientes consomem
seus outputs pelo remote state, sem criar outra VPC.

- **Subnets públicas:** recebem os Application Load Balancers.
- **Subnets privadas de aplicação:** executam as tarefas ECS, sem IP público.
- **Subnets privadas de banco:** recebem o RDS, sem exposição à internet.
- **Endpoints privados:** ECR API, ECR Docker, CloudWatch Logs e Secrets Manager,
  além do gateway S3. Não há NAT Gateway nem saída geral à internet nas tarefas.

Os endpoints de interface são compartilhados e atendem as duas AZs. Dependências externas
em runtime exigem uma revisão explícita de conectividade.

## Recursos por ambiente

| Camada | Serviço | Função |
| --- | --- | --- |
| Entrada | Route 53 + ACM + ALB | DNS, certificado TLS e terminação HTTPS na porta 443 |
| Aplicação | ECS Fargate | API privada na porta 8080, imagens Linux amd64 por digest |
| Dados | RDS PostgreSQL 17 | Persistência isolada por ambiente, com TLS e criptografia |
| Imagens | ECR | Registro privado das imagens da API e do bootstrap |
| Credenciais | Secrets Manager | Segredos separados para aplicação e operação do banco |
| Observabilidade | CloudWatch | Logs, métricas, health checks e alarmes |

Zona DNS e certificado são compartilhados. Cada ambiente tem ALB, cluster/serviço ECS,
repositório ECR, banco, segredos e security groups próprios.
O security group da API aceita a porta 8080 somente do ALB do mesmo ambiente. O banco
aceita a porta 5432 somente da aplicação correspondente, com TLS `verify-full`.

## Identidades e credenciais

A task role da API não recebe permissões para chamar serviços AWS. A execution role
permite ao ECS obter a imagem, enviar logs e injetar o segredo da aplicação no container.
O container executa sem root, com filesystem somente leitura e um volume temporário gravável.

O usuário de aplicação do PostgreSQL é separado do owner e não tem permissões de superusuário,
criação de bancos ou criação de roles. Uma tarefa operacional privada faz o bootstrap dessa
role usando segredos próprios; a pipeline habitual não repete o bootstrap.

As roles de deploy são gerenciadas em `bootstrap/ci-develop` e `bootstrap/ci-production`,
fora dos roots da aplicação. Elas usam OIDC com a identidade do backend e o Environment
correspondente do GitHub, sem chaves AWS permanentes.

O Environment `production` aceita somente a branch `main`. Cada role de CI escreve apenas
no ECR, no state/planos e no serviço ECS do próprio ambiente. As roles não podem editar IAM,
modificar banco/rede ou ler o valor dos segredos.

## Entrega e rollout

O backend executa testes Maven, build e scan da imagem. Vulnerabilidades HIGH ou CRITICAL
bloqueiam a publicação. Depois da aprovação:

1. O job carrega a mesma imagem verificada e confere seu checksum.
2. Publica no ECR do ambiente e obtém o digest imutável.
3. Gera um plano Terraform e preserva o binário e o texto no S3 privado.
4. O controle de rollout aceita somente a imagem da API e a revisão do serviço.
5. Aplica o plano salvo e exige a task definition esperada saudável no ECS.
6. Confere readiness, liveness e consultas da API por HTTPS.

Pushes em `develop` atualizam desenvolvimento; pushes em `main` atualizam produção.
Produção não exige aprovação humana por execução, mas depende do sucesso das verificações.
PRs e features não fazem deploy em produção. As actions da infra são consumidas pelo backend
por commit exato.

Mudanças em banco, rede, permissões ou configuração dos containers são recusadas pelo controle
de rollout e precisam de um plano próprio. O Terraform é o responsável pela task definition
e pela configuração do serviço.

## State e recuperação

O bucket S3 de state é privado, criptografado, versionado, acessível por TLS e protegido
contra destruição acidental. Rede, ambientes e roles de CI usam chaves de state distintas,
com locking. Os planos privados têm retenção limitada e não são publicados como artefatos públicos.

O serviço usa health checks e circuit breaker com rollback. Uma reversão automática para a task
definition anterior faz a CI falhar; o retorno à versão antiga não é aceito como sucesso da nova
entrega. Revisões anteriores da API são retidas.

Para rollback operacional, selecione o digest anterior aprovado nos inputs, revise um novo
plano e valide o serviço após o apply. Mantenha os digests locais sincronizados com o ambiente
ativo para evitar rollback involuntário. A reversão da imagem não desfaz mudanças de schema ou dados.
O RDS mantém backups de sete dias e snapshot final; uma restauração deve usar instância privada
separada antes da troca.

## Limites atuais

O MVP usa uma tarefa e RDS Single-AZ por ambiente. O SQL de inicialização roda no startup;
o rollout para a tarefa antiga antes de iniciar a nova, evitando startups concorrentes e
aceitando breve indisponibilidade. O modo `ha` requer múltiplas tarefas, Multi-AZ e operação
reforçada, além de rever a estratégia de inicialização do banco.

A API é pública e não possui autenticação. O WAF está disponível no código, mas desativado
na configuração atual. Notificações externas dependem de um canal SNS habilitado e confirmado.
States, planos, inputs e credenciais locais ficam fora do Git.

## Manter o fluxograma

O PNG do README e o SVG editável são gerados pela mesma fonte:

```bash
python3 scripts/render-architecture.py
```

O gerador usa Python 3 com Pillow, fontes Noto Sans, librsvg e Cairo. Os ícones necessários
ficam em `docs/images/aws-icons`; o SVG gerado incorpora os vetores e não depende de rede.
Ícones © Amazon Web Services, Inc., do pacote AWS Architecture Icons de 31/07/2026:
[fonte oficial](https://aws.amazon.com/architecture/icons/).
