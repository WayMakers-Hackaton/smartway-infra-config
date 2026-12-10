> Exceção temporária autorizada para develop em 09/12/2026: `database_initialization="startup"`.
> Nesse modo, a API atual executa `schema.sql` e `data.sql` na inicialização. Não há tarefa de
> migração. A tarefa privada `database_bootstrap` somente cria/reconcilia `smartway_app` e concede
> CONNECT no banco e USAGE/CREATE no schema public; as tabelas passam a pertencer à aplicação.
> O modo exige uma única tarefa (`desired_count=max_count=1`). O contrato abaixo continua sendo
> o fluxo padrão de migrações, inclusive para produção. Domínios definidos: develop em
> `smartway-develop.devopsenac.com`, produção em `smartway.devopsenac.com`.

# Contrato de integração — pendente de entrega do backend

Este arquivo descreve o que a infraestrutura precisa receber; não afirma que esses itens já
existem e não altera os projetos irmãos. Ajustes de nomes/health check devem ser combinados com
a equipe antes de habilitar o serviço. Nenhum endpoint funcional ou schema foi implementado aqui.

| Item | Interface preparada / dependência |
| --- | --- |
| Build local | Dockerfile no checkout ../smartway-backend, ou BACKEND_CONTEXT apontando a um checkout compatível |
| Imagem cloud | Linux amd64 no ECR provisionado; referência imutável por sha256; pipeline de publicação pertence ao backend |
| Processo | Porta 8080, usuário sem root, diretório /app/tmp gravável e limite de memória do container respeitado |
| Configuração | SPRING_PROFILES_ACTIVE local/cloud; SPRING_DATASOURCE_URL, SPRING_DATASOURCE_USERNAME e SPRING_DATASOURCE_PASSWORD |
| Saúde | GET /actuator/health/readiness retorna 200 quando aplicação e banco estão prontos; curl disponível para o health check interno |
| TLS RDS | Bundle CA oficial atualizado disponível em /app/rds-ca.pem, ou ajuste da URL TLS na integração; verify-full em cloud |
| Migrações | Executável/argumentos reais na mesma imagem, configurados em migration_entrypoint e migration_command; saída zero somente ao concluir |
| Configuração da migração | migration_environment para flags não secretas definidas pelo backend; nenhum comando fictício preenchido por padrão |
| Credenciais da migração | SPRING_DATASOURCE_* com owner, APP_DB_PASSWORD por Secrets Manager para provisionar/reconciliar a role limitada, se esse for o mecanismo aprovado |
| Usuário do serviço | smartway_app previamente criado pela tarefa controlada, com somente os privilégios necessários ao schema real; API não recebe owner nem executa Flyway em cloud |
| Seed/demo | SQL fornecido pelo backend, explícito e revisado; nunca carregado em cloud automaticamente |

O profile Compose `backend` é opt-in. A fundação Terraform funciona com enable_application=false.
Para habilitar a aplicação é obrigatório informar migration_command não vazio, além de digest e
domínio. Preencher variáveis não substitui testar a imagem e o comportamento das migrações.
A tarefa não deve depender de código Java que foi gerado fora do escopo e retirado deste repo.

O script verify-service.py confere a task definition esperada, rollout, contagem e readiness HTTPS;
ele não presume GET /api/trechos nem qualquer outro contrato funcional ainda não entregue.

O frontend permanece fora da infraestrutura; futuramente deverá receber a URL HTTPS da API pelo
mecanismo definido em seu próprio projeto. Não há implementação nem workflow Flutter neste repo.
