# FlickVsFly • Versão de publicação • Etapa 10C

## Situação da entrega

O pacote está pronto para configurar. O site continua fora do ar até a publicação autorizada pelo dono. O HTML privado é uma prévia local. As contas, os votos e as partidas de teste dessa prévia não são importados automaticamente no projeto online.

| Conteúdo | Finalidade |
|---|---|
| PUBLICAR/ | Arquivos que vão para o site, incluindo a subpasta mapas/ |
| supabase.sql | Instalação ou atualização do banco no projeto dedicado |
| testes/ e testes-banco.mjs | Validação fora do site |
| LEIA-ME.md | Instalação, administração e recuperação |

**Ao publicar em outra etapa**, use a pasta PUBLICAR completa como raiz do site. O arquivo index.html deve ficar no mesmo nível de config.js, site.js, estilo.css, supabase.js, LICENCAS.txt e da pasta mapas. Nunca envie o ZIP inteiro como conteúdo do Pages.

A verificação opcional `python testes/integridade.py` compara a lista de arquivos, os hashes dos scripts fixos, o CSS e os radares. Depois de preencher config.js, use `python testes/integridade.py --exigir-config` para conferir também o formato da URL e da chave publicável. Esses comandos só leem o pacote local. As confirmações de conexão e de permissões precisam de um ambiente configurado.

## Atalhos para o grupo

- **Jogar** permite preencher a sala e montar as equipes. O ADM pode selecionar uma das três sugestões disponíveis e confirmar a MD1, MD3 ou MD5.
- **Histórico** permite filtrar por mapa, jogador e situação da demo. Em uma partida pendente, escolha **Adicionar demo** para completar o registro no lugar.
- **Rodadas** mostra o lado vencedor de cada round. Selecione o número para abrir o radar daquela rodada. O placar da partida acompanha as equipes A e B ao longo das trocas de lado.
- **Confrontos** abre o duelo no radar ao escolher uma célula. Use **Inverter duelo** para trocar a perspectiva. A lista apresenta as eliminações de ambos os jogadores, a arma e a rodada.
- **Meu perfil** permite ver recordes e comparar jogadores. **Administração** concentra as permissões, temporadas, pesos, fotos e cópias do grupo.

## Qual arquivo abrir

Para testar o fluxo sem internet, use a prévia privada FlickVsFly.html entregue à parte. No rodapé, escolha **Testar primeiro acesso**. O teste usa uma conta fictícia e não solicita senha. Envie um apelido e um link de Steam de exemplo como `https://steamcommunity.com/id/testeflick11`. Escolha **Voltar como dono** e acesse **Administração → Membros e permissões**. Escolha **Criar perfil** ou o cadastro de um convidado e confirme a aprovação. A mesma opção do rodapé volta ao jogador de teste. Para retornar ao dono, use **Trocar jogador de teste**.

Este ZIP é o código de preparação para o ambiente online. A conexão vem em branco. O fluxo foi exercitado com simulações e banco PostgreSQL em memória. A verificação com o Discord, o projeto Supabase e o endereço de produção ainda está pendente.

## Como registrar uma partida

Abra **Histórico → Importar partida** ou, dentro da série, **Registrar mapa**. Para salvar partidas antigas, ajuste data e hora durante a conferência. Quando o horário não vem do registro anterior, o formulário sugere o horário atual do computador.

- **Tabela da Steam**. Copie os dez jogadores e o placar entre os dois times. Cole na caixa e clique em **Ler tabela**. O leitor aceita a tabela HTML, texto tabulado e a tabela em Markdown com links. Confira o mapa, a data e os vínculos. O registro já entra nas estatísticas e mostra **Demo pendente**. Um ADR ausente fica em branco.
- **Demo**. Selecione ou arraste um arquivo .dem ou .dem.bz2. Aguarde a leitura, confira as equipes e salve. O resultado inclui o ADR quando há dano disponível. A situação **Completa** indica que o registro já recebeu o replay. Abra as abas no Histórico para consultar as análises de cada mapa. Se o arquivo falhar, tente novamente com o replay completo. Um erro de leitura em uma partida pendente é assinalado sem alterar o placar.
- **Manual**. Use a escalação da sala, a escalação do próximo mapa da série ou preencha os dez lugares. É possível escolher jogadores cadastrados e digitar apelidos para convidados novos. Estatísticas desconhecidas podem ficar em branco.
- **Completar um registro**. No Histórico, expanda a partida e clique em **Adicionar demo**. Para evitar duplicidade, o site compara o placar, o mapa quando conhecido e os cinco jogadores de cada lado. Pode inverter a ordem das equipes e permite revisar os vínculos antes da confirmação. O identificador original e o vínculo da série são preservados.
- **Vínculos**. O SteamID numérico tem prioridade. Se o perfil usa um apelido na URL da Steam, confira o nome sugerido ou selecione o cadastro correto. O sistema reaproveita vínculos numéricos dos mapas gravados. Um SteamID conhecido em outro perfil precisa ser corrigido antes de salvar.
- **Participantes**. Cada mapa usa duas equipes fixas de cinco. Faça substituições somente entre mapas em **Histórico → Série → Substituir jogador**.

## Leitura local e limites

O navegador usa o leitor incluído no pacote em um Web Worker. É possível cancelar a leitura. O arquivo e o nome do arquivo não são enviados ao banco. O formulário salva placar, resumo por jogador, SteamIDs disponíveis e dados compactos das mortes. O identificador da análise é calculado sobre os dados extraídos. O arquivo original continua com o ADM. Guarde-o se quiser extrair novas estatísticas futuramente. A trajetória é comprimida e carregada sob demanda. O radar online usa as imagens de mapas/ quando o mapa e o andar correspondentes são abertos. O histórico monta o placar completo ao expandir a partida. Os dados extraídos nesta versão não substituem o replay para todas as análises futuras.

O leitor espera uma partida 5 × 5 completa, com placar final e rodadas coerentes. Aceita até 900 MiB descompactados. O consumo temporário depende do tamanho do replay, do navegador e da memória livre. O limite do registro JSON da partida no banco é 1.200.000 bytes, com até 2.500 eventos de morte e trajetória armazenada separadamente. A confirmação salva os dados compartilhados para os membros aprovados. A prévia particular guarda o histórico apenas no armazenamento local do navegador e avisa quando uma alteração não pôde ser persistida.

O script inclui o leitor de replays do projeto, adaptado para obter SteamIDs e executar em um worker clássico. Os avisos estão em PUBLICAR/LICENCAS.txt e na tela de importação. A política da página permite a compilação de WebAssembly do leitor com a diretiva específica [wasm-unsafe-eval](https://developer.mozilla.org/en-US/docs/Web/HTTP/Reference/Headers/Content-Security-Policy/script-src). Não habilite a expressão ampla de avaliação de JavaScript.

## Repetir a validação da importação

- Na raiz do pacote extraído, use `node --test testes/balanceamento.cjs testes/series.cjs testes/importacao.cjs testes/perfil.cjs testes/temporadas.cjs`, `node testes-banco.mjs` e `python testes/integridade.py`.
- Para a validação opcional com um replay local, configure PREVIA com o caminho do HTML privado, DEMO_RAW e DEMO_BZ2 com as duas versões da mesma gravação, DEMO_MAPA com o nome exibido do mapa e COM_BANCO com 1. Execute `python testes/fluxo.py`. A referência usada foi Nuke. Os arquivos de teste e os caminhos particulares não precisam estar no repositório.
- O ensaio de duas contas usa PostgreSQL em memória e intercepta o tráfego no navegador. Teste o login real, a configuração do provedor e a sincronização entre dispositivos somente após a publicação ser autorizada.


## Antes de publicar

- Somente o conteúdo de **PUBLICAR** pertence ao site. Mantenha fora do repositório público a prévia, as fotos particulares, os dados de teste, os replays, as exportações e os scripts SQL.
- Hospede o site em uma origem HTTPS sob seu controle. Scripts servidos pela mesma origem podem compartilhar o acesso a dados do navegador. Se o mesmo domínio hospeda outros projetos, prefira um domínio exclusivo do grupo.
- Proteja as contas de publicação e de administração com autenticação multifator. Não compartilhe senhas, chaves secretas ou códigos de acesso.
- Antes de migrar um grupo existente, faça backup e teste a restauração em ambiente isolado. Não execute um script de criação antigo junto com o novo.

## Configuração quando a publicação for autorizada

### 1. Supabase

1. Defina a URL final da página, incluindo a pasta do projeto e a barra no final. Um exemplo é `https://SEU-USUARIO.github.io/FlickVsFly/`.
2. Em um projeto dedicado, confira se pgcrypto está disponível no esquema extensions. A instalação tenta habilitá-lo se estiver ausente. Para instalar, aplique o arquivo **supabase.sql** da raiz com o SQL Editor. Ele instala as tabelas ou migra a estrutura do pacote anterior em uma transação. Não exponha o esquema `flick` pela Data API. A função pública `fv_api` precisa estar disponível no esquema `public`.
3. Nas configurações de autenticação, defina a URL final como **Site URL** e como retorno permitido em **Redirect URLs**. Use o endereço exato. Deixe o cadastro aberto pelo Discord. Desative login por e-mail, anônimo e outros provedores. O servidor exige sessão OAuth ativa e conta com identidade exclusiva do Discord. Se já houver identidades de outros provedores, revise a migração desses usuários antes de prosseguir.
4. No provedor Discord, copie a URL de retorno mostrada pelo Supabase, normalmente terminada em `/auth/v1/callback`.

### 2. Discord e GitHub Pages

1. Crie a aplicação no [portal do Discord](https://discord.com/developers/applications). Em OAuth2, cadastre a URL de retorno **do Supabase**. O retorno do Discord e o retorno ao site são dois endereços diferentes.
2. Informe Client ID e Client Secret apenas no painel do provedor Discord do Supabase e ative a integração. A aplicação não solicita permissões adicionais de bot ou servidor. O provedor pode solicitar e-mail. O site não exibe o e-mail aos membros do grupo.
3. Em **PUBLICAR/config.js**, preencha somente a URL HTTPS do projeto Supabase e a chave **publicável** iniciada por `sb_publishable_`. Chaves secretas, service_role e senhas ficam fora do navegador e do GitHub. O pacote inclui o cliente JavaScript e as licenças.
4. Quando autorizado, publique os arquivos de dentro de PUBLICAR na raiz do site. No Pages, escolha a origem de publicação que contém o index.html. Confira a URL final e o HTTPS. A versão online não aceita login quando aberta com duplo clique.
5. O login usa PKCE. Termine a autorização na mesma aba. A sessão usa sessionStorage e a aplicação descarta os campos de tokens do provedor antes de gravar a sessão. Para encerrar uma sessão no dispositivo, use **Minha conta → Sair**.

### 3. Primeiro dono

1. Entre pelo Discord, informe o link público da Steam e envie o pedido. Confira o ID numérico mostrado na tela de espera com o ID da sua própria conta no Discord.
2. Em um banco novo, no SQL Editor, substitua os números abaixo pelo seu ID confirmado. O primeiro visitante nunca recebe o papel de dono automaticamente.

```sql
select flick.owner('123456789012345678');
```

3. Volte à página e clique em **Atualizar**. Se o banco já tinha um dono, não repita essa operação. Se o dono antigo estiver sem jogador, use a tela de membros para vincular o próprio perfil.
4. Para incluir as imagens CT e TR, abra a seta da conta na prévia local, escolha **Preparar arquivos para o site** e baixe as duas fotos. Envie-as no site configurado em **Administração → Fotos de CT e TR**. Os dados das partidas da prévia não são enviados automaticamente.
5. Para aproveitar uma tabela da prévia, use o mesmo menu para copiá-la e cole em **Histórico → Importar partida**. Confira data, mapa e associações. Use o link da Steam consistente com o do cadastro. O avatar da Steam é aproveitado quando está disponível na tabela e o jogador ainda não tem foto. Não há consulta automática de avatar a partir de um link digitado. A foto personalizada pode ser enviada em Editar perfil.

## Acesso do grupo

| Situação | Acesso no site |
|---|---|
| Sem sessão | Tela de login |
| Pedido pendente | Consulta e correção do próprio pedido |
| Jogador aprovado | Consulta do grupo, avaliação dos demais, simulação dos times, edição do próprio Premier, pico e foto |
| Administrador | Aprovação como jogador, bloqueio de membros comuns, cadastro de convidados, gerenciamento de jogadores, escalações, partidas e temporadas |
| Dono | Também promove ou remove administradores, desbloqueia contas e altera pesos e imagens das equipes. Pode exportar e restaurar backups |
| Bloqueado | Sem acesso ao conteúdo do grupo |

A aprovação exige conferência humana. A Steam não é autenticada. Tanto `https://steamcommunity.com/id/apelido` quanto `https://steamcommunity.com/profiles/76561198000000000` são formatos aceitos. Um link de apelido e um link numérico podem apontar para a mesma pessoa. Normalize manualmente os dois cadastros antes de aprovar. Se o endereço já estiver associado a uma conta, investigue o vínculo antes de criar outro.

**Histórico de convidado.** Cadastre-o em Jogadores. Na aprovação, escolha esse cadastro. Um link idêntico é sugerido. Um convidado sem Steam pode receber o link depois da conferência. O vínculo preserva o identificador, o histórico, a foto e os valores já cadastrados. O pedido preenche apenas valores ausentes. Se o pedido mudar enquanto estiver aberto, atualize a lista e confira novamente.

O bloqueio mantém o perfil vinculado e deixa de considerar os votos dessa conta enquanto ela estiver bloqueada. O dono pode restaurá-la. Ao mudar o vínculo de uma conta para outra pessoa, os votos que ela deu são descartados após confirmação. O site mostra a cada jogador só seu voto e a mediana a partir de cinco votos válidos. A migração guarda a escala anterior em `flick.votes_legacy` sem misturá-la à nova. O banco guarda os insumos e valida os pesos. O navegador calcula o Flick Rating e sua contribuição por componente.

## O que conferir antes de convidar o grupo

1. Confira a origem de publicação e a integridade dos arquivos. Execute `python testes/integridade.py` na raiz do ZIP extraído. O navegador confere os hashes de site.js, supabase.js e estilo.css referenciados em index.html. Se editar um desses três arquivos, revise as mudanças, mantenha as quebras de linha LF e só então rode `python testes/integridade.py --atualizar`. Publique o index.html e os três arquivos juntos. O config.js é editável e fica fora dos hashes. Proteja o acesso de escrita ao repositório. Quem altera o HTML também pode alterar os hashes.
2. Revise HTTPS, o domínio do projeto, a lista de retornos exatos, os provedores ativos, os limites de autenticação e os responsáveis pelo repositório e pelo banco. Confira que apenas a chave publicável e a URL do projeto estão na configuração. Desative vínculos manuais com outros provedores. Se o grupo quiser impedir que desconhecidos façam até mesmo um pedido de ingresso, será preciso um controle adicional de convites. A aprovação atual protege o acesso aos dados do grupo.
3. Em dois perfis de navegador, valide a autorização real no Discord, a volta à mesma aba, a renovação da sessão e o cancelamento. A função confere o usuário autenticado, a validade e origem OAuth, a sessão ativa e a identidade única do Discord. Confirme esses campos no ambiente real antes de abrir o acesso. Nunca copie tokens ou códigos de retorno em mensagens de suporte.
4. Com a segunda conta pendente, confirme que apenas o pedido dela aparece. Faça a aprovação pelo ID do Discord e confira a Steam com a pessoa. O envio aceita cinco mudanças do pedido por conta a cada janela de 60 segundos. Reenviar o mesmo pedido não consome esse limite. O controle não cobre outras operações, múltiplas contas ou tráfego excessivo.
5. Teste a promoção, a retirada da função de ADM e o bloqueio com a tela do outro jogador aberta. A API verifica a permissão em cada consulta. O site consulta mudanças ao voltar à aba ou a cada cinco segundos em Jogar e 30 nas demais telas com a aba visível, conexão ativa e interface livre. O bloqueio impede novas consultas ao grupo. Dados já vistos, copiados ou baixados continuam em poder de quem os recebeu. Uma queda de rede pode atrasar a atualização da tela.
6. Saia e recarregue a página. A sessão desta aba deve ser removida até quando o servidor não confirmar a saída. Nessa situação, a revogação remota continua incerta. Em computador compartilhado, feche as abas e saia também do Discord. O login do Discord e a sessão do site são independentes.

### Se houver suspeita de acesso indevido

O dono deve bloquear a conta afetada, revisar o histórico de administração disponível nos serviços e encerrar as sessões comprometidas. Se algum segredo tiver sido publicado, revogue-o no serviço de origem antes de corrigir a publicação. Guarde o backup em local privado. Confira as permissões com uma segunda conta antes de reabrir o acesso.

### Escopo da revisão

As verificações foram locais. Os testes de banco simulam o esquema de autenticação e exercitam as funções e permissões em PostgreSQL. Os testes do navegador interceptam o tráfego e usam o cliente incluído no pacote. A verificação de integridade detecta divergência de bytes nos três arquivos. As regras de autenticação dos serviços, a entrega pelo GitHub Pages e o acesso real às contas ainda exigem validação quando a publicação for autorizada.


## Testes isolados

- Na raiz extraída do ZIP, com Node.js 24, rode `npm install --no-save @electric-sql/pglite@0.6.3` e `node testes-banco.mjs`. A estrutura anterior de teste é usada somente no banco em memória. Nenhum teste de banco usa credenciais reais.
- Com Python 3.10 ou mais novo, instale Playwright com `python -m pip install playwright` e o Chromium com `python -m playwright install chromium`. Execute `python testes/fluxo.py`. Os retornos externos são simulados. Para incluir os testes da prévia privada, use a variável PREVIA apontando para a cópia particular do HTML ou mantenha a cópia ao lado do ZIP extraído, na pasta em que executar o comando. Não a coloque em PUBLICAR.
- Antes de liberar para os amigos, valide o retorno OAuth, a identidade do dono, dois usuários reais com papéis diferentes, o bloqueio, a saída e a proteção dos dados no ambiente configurado.

## Documentação de referência

[Login Discord](https://supabase.com/docs/guides/auth/social-login/auth-discord) · [Origem do GitHub Pages](https://docs.github.com/en/pages/getting-started-with-github-pages/configuring-a-publishing-source-for-your-github-pages-site) · [Segurança de dados do Supabase](https://supabase.com/docs/guides/database/secure-data) · [PKCE](https://supabase.com/docs/guides/auth/sessions/pkce-flow) · [Sessões](https://supabase.com/docs/guides/auth/sessions) · [Identidades](https://supabase.com/docs/guides/auth/identities) · [Permissões do banco](https://supabase.com/docs/guides/database/postgres/row-level-security) · [Chaves](https://supabase.com/docs/guides/getting-started/api-keys) · [GitHub Pages](https://docs.github.com/en/pages/getting-started-with-github-pages/creating-a-github-pages-site) · [Retornos de autenticação](https://supabase.com/docs/guides/auth/redirect-urls) · [Limites de autenticação](https://supabase.com/docs/guides/auth/rate-limits) · [Integridade dos recursos](https://developer.mozilla.org/en-US/docs/Web/Security/Subresource_Integrity)
## Sala, formação e confirmação

1. Abra **Jogar**. Na prévia particular já há dez nomes para experimentar. **Nova sala** limpa os participantes e as regras atuais, preservando o histórico. Em uma instalação nova, a sala começa vazia.
2. O ADM pode salvar uma lista incompleta em **Escolher jogadores**. Cada membro aprovado entra ou sai com o próprio perfil. O ADM também pode cadastrar convidados e selecioná-los. Na prévia, use o menu da conta para trocar de jogador de teste. A simulação fica no navegador.
3. Em **Regras**, selecione de duas a cinco pessoas para jogar juntas ou duas para jogar separadas. Adicione cada regra e salve o conjunto. Os vínculos se combinam, inclusive entre grupos. Se alguém sair, os vínculos diretos dessa pessoa saem com ela.
4. Ao completar dez, examine até três opções. O algoritmo elimina divisões que desrespeitem as regras. Entre as 126 divisões sem repetir lados invertidos, a ordem usa 80% da diferença absoluta entre os totais e 20% da soma das diferenças absolutas entre jogadores de mesma posição na lista ordenada por força. O Δ é a diferença entre as médias. Os pesos do Flick Rating permanecem independentes.
5. Escolha Flick Rating, Premier, notas, sorteio ou montagem manual. Nos modos sorteio e manual a comparação numérica usa o Flick Rating. Para trocar, clique em um jogador de cada equipe. A inversão de lados e a montagem manual também respeitam os vínculos. **Copiar times** prepara o texto para colar no Discord.
6. **Confirmar times** é exclusivo do ADM e do dono. A formação fica travada até a reabertura ou uma nova sala. Arquivar ou bloquear alguém da formação libera a vaga e retira a confirmação.
7. Na versão para publicação o site consulta a sala a cada cinco segundos em Jogar e a cada trinta nas outras páginas, com a aba ativa. O estado leve evita recarregar todas as fotos a cada entrada. Quando um ADM abre um seletor, mudanças concorrentes são conferidas ao salvar. Uma edição antiga é recusada e a lista atual é exibida.

Para repetir os testes após instalar as dependências descritas no guia, rode `node --test testes/balanceamento.cjs testes/series.cjs testes/importacao.cjs testes/perfil.cjs testes/temporadas.cjs` e `node testes-banco.mjs`. Para testar também duas contas com o SQL em memória, defina a variável de ambiente COM_BANCO como 1 antes de executar `python testes/fluxo.py`. Inclua PREVIA para testar a versão privada. As contas do Discord são simuladas.

## Séries

- Em Jogar, escolha MD1, MD3, MD5 ou Só times antes da confirmação. Usei MD1 como padrão. Cada série tem seu próprio placar e duas equipes fixas A e B. A troca de lado dentro do CS2 não altera os vínculos da série.
- Em Histórico, abra a série para registrar o mapa seguinte, substituir jogadores, vincular mapas anteriores em ordem de jogo, indicar a ordem A/B, interromper, declarar empate ou reabrir um encerramento manual. Ao desvincular, a partida permanece no histórico. Só séries vazias podem ser excluídas diretamente.
- A série fica agendada até o primeiro mapa, depois em andamento até atingir a maioria de vitórias ou esgotar os mapas. Mapa empatado consome uma posição. Se o limite for atingido com vitórias iguais, a série termina empatada. O ADM pode encerrar antecipadamente como empate após um mapa ou interromper sem vencedor. Mapas extras após o resultado decisivo são recusados.
- Estatísticas separa vitórias em mapas e séries. Cada jogador com pelo menos um mapa conta uma vez na série finalizada ou empatada. Uma interrupção não gera vitória em série. As escalações individuais preservam quem de fato jogou cada mapa. Cada mapa tem duas equipes fixas de cinco. As substituições ocorrem somente entre mapas.
- Testados no navegador dois mapas de uma MD3 com substituto, placar agregado, término antecipado, interrupção, empate, reabertura e séries históricas. Validados no banco local a transação de mapa e série, a proteção contra edição antiga, os papéis e a rejeição de mapa excedente. Também foi testada uma MD3 de três mapas, com substituição entre o primeiro e o segundo, votação, regras de escalação e validação dos resultados depois de recarregar. A publicação permanece pendente.


## Análises da demo

Em Histórico, abra uma partida completa. Escolha uma célula em Confrontos para ver as eliminações nos dois sentidos e o radar. A camada Eliminações usa o local do atacante e Mortes usa o da vítima. O duelo cobre os dois andares e o lado do primeiro jogador. Os totais de região combinam os andares. Há dez mapas com imagem e calibração. Demos salvas antes desta versão precisam de Reprocessar demo no próprio registro para incluir os novos dados.

Posições enquanto vivo entre fim da compra e fim da rodada, cerca de 8 Hz. Distância horizontal estimada, sem contar altura. Trajetos comprimidos em gzip de até 2,4 MB são lidos separadamente, mediante acesso aprovado. Se faltar suporte à compressão ou o limite for ultrapassado, ficam as demais estatísticas. Não são salvos o arquivo da demo, áudio ou chat.

KAST conta rodadas com kill, assistência, sobrevivência ou morte trocada em até 5 s. Abertura é a primeira eliminação adversária até o fim da rodada. Clutch conta a situação do último jogador vivo contra 1 a 5 adversários e o resultado da rodada. A precisão é estimada pelo dano associado ao disparo. Dinheiro, equipamento e utilitários dependem dos eventos registrados. Classes de compra são estimativas por equipe no fim da compra. Pistolas nas rodadas 1 e 13. O aproveitamento por bomb considera pós-plant, com vitória CT como retake. Os indicadores próprios podem divergir dos exibidos pelo jogo. Replay tático 2D fica para uma atualização futura.


## Perfis

Em Meu perfil ou ao selecionar um jogador, abra Desempenho e recordes, Comparar jogadores, Duplas e rivais ou Mapa de calor. As relações contam mapas jogados, com indicadores próprios para dupla e adversário. Só os duelos exigem demo. A comparação aceita o filtro por mapa e usa o histórico inteiro ou apenas os mapas juntos ou em oposição. Os demais painéis respeitam também o limite de partidas recentes.

A evolução do Flick Rating é uma reconstrução pelas partidas disponíveis até cada data, com Premier, mediana e pesos atuais. Alterações nesses valores mudam a curva reconstruída. O mapa de calor agrega apenas as demos compatíveis e indica quando uma trajetória não pôde ser lida.


## Temporadas, ranking e recordes

Dono e ADM podem abrir e encerrar temporadas em Administração, Ranking ou Estatísticas. Ao abrir, o início opcional pode incluir jogos passados. Os intervalos não se sobrepõem e usam a data da partida. O início é inclusivo e o encerramento é exclusivo. Só entram na contagem de séries do período aquelas com todos os mapas no intervalo. Geral continua disponível e o Flick Rating usa sempre o histórico geral.

Os títulos descrevem o critério e a amostra. Não há mínimo de mapas e resultados empatados dividem o título. A sequência de vitórias considera mapas jogados pelo participante e termina com empate ou derrota. Aces, clutches, dano aliado e outras marcas de eventos dependem das demos detalhadas.


## Cópias e restauração

- Em Administração, o relatório de histórico e jogadores é um JSON de consulta disponível a administradores. Ele omite os votos individuais e as trajetórias. Somente o dono tem o painel **Backup e restauração**.
- No ambiente online, o SQL usa pgcrypto instalado em extensions. A chave de proteção do arquivo é gerada no banco, em flick.backup_keys, e continua no projeto. Esta cópia permite voltar a um estado anterior do mesmo grupo com o mesmo dono e os mesmos vínculos. Não permite recuperar um projeto apagado. Mantenha uma cópia independente do banco, incluindo as chaves, em armazenamento privado. Não coloque nenhuma chave ou cópia no GitHub.
- O arquivo inclui cadastro de jogadores, partidas, estatísticas, trajetórias, séries, temporadas, sala, pesos, tema e votos. Os votos são restaurados no servidor. Contas, papéis, bloqueios, pedidos de entrada e sessões atuais são preservados. Perfis novos já vinculados a contas são mantidos. Em caso de conflito de vínculo ou nome, a operação falha. Alterações posteriores em jogos, votos e configurações são substituídas. Convidados sem vínculo criados após a cópia são removidos.
- Use **Baixar backup** antes de alterações importantes. Para restaurar, escolha um arquivo que você mesmo gerou, use **Conferir arquivo**, compare datas e quantidades, digite RESTAURAR e confirme. Se a sala ou os registros mudarem, confira novamente. O servidor processa a restauração em uma transação. O limite do aplicativo é de 48 MB de conteúdo cifrado, antes de base64. O transporte e os limites do ambiente hospedado precisam de validação. Para grupos maiores, use backup independente do banco.
- Na prévia, o arquivo local usa uma senha de no mínimo oito caracteres e inclui as contas simuladas. Guarde a senha. Use apenas arquivos próprios. A prévia e o banco usam formatos diferentes. A capacidade local depende do armazenamento do navegador e a prévia não oferece isolamento entre os participantes simulados.
- O teste de banco cria uma base PostgreSQL temporária, com autenticação simulada, verifica permissões e recusa arquivos alterados, confirma a preservação dos registros e a restauração. O ensaio opcional no Chromium também recupera as posições de uma partida depois de excluí-la no ambiente descartável.

