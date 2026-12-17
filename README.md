# Gestão

Escala do corpo docente: professores, turmas, ausências/substituições, quadro do dia e produtividade por carga horária.

O sistema é um único arquivo, `index.html`. Ele guarda os dados de um destes dois jeitos:

| Modo | Quando | Onde ficam os dados |
|---|---|---|
| Navegador | `SUPABASE_URL` e `SUPABASE_ANON_KEY` vazios (padrão) | `localStorage` de cada navegador; ninguém mais vê |
| Supabase | as duas constantes preenchidas | banco Postgres no Supabase, compartilhado e em tempo real |

## Conectar ao Supabase

1. **Crie o projeto** em <https://supabase.com> (New project).
2. **Crie o banco e as contas:** todo o SQL está num arquivo só, [`supabase/schema.sql`](supabase/schema.sql).
   No bloco **CONTAS**, no fim do arquivo, troque as senhas `TROQUE-...`. Depois, no projeto, abra **SQL Editor → New query**, cole o arquivo inteiro e clique em **Run**.
   O script pode ser rodado de novo sem perder dados e sem trocar a senha de quem já existe. Uma conta nova com a senha ainda em `TROQUE-...` não é criada: aparece um aviso.
   **Não faça commit do arquivo com as senhas reais**, porque o repositório é público.
3. **Pegue as credenciais** em **Project Settings → API**:
   - *Project URL*
   - chave **anon** / **publishable** (nunca a `service_role`)
4. **Preencha no `index.html`** (bloco "CONFIGURAÇÃO DO SUPABASE"):
   ```js
   const SUPABASE_URL = 'https://SEU-PROJETO.supabase.co';
   const SUPABASE_ANON_KEY = 'sua-chave-anon';
   ```
5. **Abra o sistema.** Se a conexão falhar, aparece um aviso em vermelho no rodapé do menu lateral. Conectado, nenhuma mensagem aparece.

## Onde hospedar

O modo Supabase precisa de uma hospedagem comum de página estática, por exemplo GitHub Pages, Netlify ou Vercel.
O link de artifact do claude.ai **não** acessa o Supabase (a página roda num ambiente que bloqueia conexões externas); ali o sistema funciona só no modo navegador.

## Evitar que o Supabase pause

No plano gratuito, o Supabase pausa o projeto depois de 7 dias sem uso. O workflow
[`.github/workflows/manter-supabase-ativo.yml`](.github/workflows/manter-supabase-ativo.yml)
faz uma consulta simples (`professores?limit=1`) toda segunda e quinta, às 9h de Brasília.

O workflow usa a mesma URL e chave publishable do `index.html`, que são públicas, então não precisa de secrets.
Se trocar de projeto Supabase, atualize os dois arquivos.

Para testar: na aba **Actions**, abra **Manter Supabase ativo** e clique em **Run workflow**. Deve terminar com ✅ e `HTTP 200`.

O GitHub desativa workflows agendados em repositórios sem nenhum commit há 60 dias e avisa por e-mail.
Se isso acontecer, reative na aba **Actions**.

## Segurança

Quem abre o link só **consulta** a escala (calendário, status do dia, quadro do dia, pendências) e pode **reservar notebooks**.
Cadastrar, editar, remover e ver a **Produtividade** exige entrar como administradora (botão **🔐 Entrar**).

| Administradora | E-mail |
|---|---|
| Rosileia | `rosileia@example.com` |
| Adriele | `adriele@example.com` |

As senhas **não ficam no repositório**, que é público. Elas são definidas no Supabase.

- **Modo Supabase:** as contas são criadas pelo bloco **CONTAS** no fim do [`supabase/schema.sql`](supabase/schema.sql) (veja "Conectar ao Supabase").
  O banco só aceita gravação de contas com `app_metadata.role = 'admin'`, então a proteção vale mesmo para quem tentar gravar fora da tela.
  Troque a senha em **Authentication → Users**. Desative cadastros públicos em **Authentication → Sign In / Providers → Allow new users to sign up**.
- **Modo navegador:** as contas estão em `ADMINS_LOCAIS` no `index.html`, com a senha guardada como hash SHA-256.
  O hash vem vazio, o que desativa o login nesse modo. Para ativar, gere um com `await sha256('senha')` no console do navegador e use uma senha diferente da do Supabase.
  A conferência é feita na própria página, então isso só separa as telas e **não protege os dados**. Para proteção de verdade, use o Supabase.
- A leitura dos dados continua pública, então a Produtividade fica escondida na tela, mas os números que ela usa podem ser lidos pela API por quem tiver o link.

## Calendário escolar

O calendário oficial de 2027 (`Calendario Escolar SEDUC-GO 2027.csv`) está copiado dentro do `index.html`, na lista `CALENDARIO_ESCOLAR`. Ele aparece nos calendários da Escala e dos Notebooks, com uma cor por categoria e uma legenda embaixo:

- **Feriado** (vermelho), **Recesso** (laranja), **Férias** (azul-petróleo), **Marco do ano letivo** (verde), **Trabalho Coletivo** (roxo), **Avaliação/Bimestre** (azul) e **Evento escolar** (rosa).
- Eventos de vários dias, como as férias, aparecem numa barra só.
- Todo dia marcado como **não letivo** (feriado, recesso, férias e eventos sem aula) fica com o fundo pintado e conta como dia sem aula: as turmas não entram na escala nem nas horas desse dia.
- No status de hoje e no quadro do dia, os eventos do dia aparecem em faixas coloridas.
- Nos anos sem calendário escolar, valem os feriados nacionais calculados. Para outro ano, acrescente as linhas na lista `CALENDARIO_ESCOLAR`.

## Notebooks

A aba **Notebooks** (menu lateral) serve para reservar os notebooks das cases. Ela é aberta a quem tem o link, sem login: a pessoa escolhe o próprio nome na lista de professores cadastrados.

**De onde vêm as cases.** Elas saem do Inventário:

- Um **notebook** é um item cuja descrição (ou categoria) começa com "Notebook", como *Notebook Dell*. Um item como *Carregador de notebook* não conta.
- A **case** é a *Sala/Local* desse item, como *Case 1*.
- A **quantidade** da case é a soma desses itens nela.

Para cadastrar uma case com 20 notebooks, registre no Inventário "20 notebooks Dell" com Sala/Local "Case 1".

**Como reservar.** Toque em **Reservar notebooks**, num dia do calendário ou numa célula do quadro *Livres hoje*. Depois escolha:

- o seu nome;
- o dia e o turno (Manhã, Tarde ou Noite);
- a case;
- a quantidade, ou **Case inteira**, que só aparece se ninguém reservou nada dela naquele turno.

O nome, o turno e a case ficam lembrados no aparelho.

**Mais detalhes:**

- O quadro *Livres hoje* mostra quantos notebooks sobram em cada case e turno.
- O calendário usa a mesma visão Semanal/Mensal da Escala. Cada reserva aparece como *Turno · Professor · Case (quantidade)*.
- A janela de reserva lista as reservas do dia, com o nome de cada professor e os botões **Editar** (muda professor, dia, turno, case ou quantidade; só de hoje em diante) e **Cancelar**.
- Cada professor tem uma reserva só por case, dia e turno. Se reservar de novo na mesma case e turno (ou editar uma reserva para cair onde já tem outra), as quantidades se somam numa reserva única. A janela avisa antes de salvar.
- O banco não deixa reservar mais notebooks do que a case tem, nem dias passados, mesmo com duas pessoas reservando ao mesmo tempo. Reservar e editar passam pela função `salvar_reserva_notebook()`.
- Qualquer pessoa cancela reservas de hoje em diante; as de dias passados, só administradoras.
- Quem não está logado vê só o nome e o total de cada case (função `cases_notebooks()`). O resto do inventário continua fechado.

## Solicitação de Materiais

A aba **Solicitação de Materiais** (menu lateral) é aberta a quem tem o link, sem login, como a dos Notebooks. O professor toca em **Nova solicitação** e preenche:

- o seu nome (fica lembrado no aparelho);
- a **Unidade Curricular** (obrigatória; sugere a disciplina do professor e as UCs já pedidas);
- o **bimestre** em que geralmente vai usar (obrigatório): marque um ou mais entre 1º, 2º, 3º e 4º, ou **Todos**;
- para quando e a turma ou finalidade (os dois são opcionais);
- um ou mais itens, com a quantidade. Cada item é da categoria **Material** ou **Software**:
  - **Material**: a lista sugere os itens do Inventário, mas aceita qualquer material digitado;
  - **Software**: o nome do software e duas respostas obrigatórias, **é homologado?** e **precisa de instalação?** (Sim ou Não). Na lista, aparecem com o selo *Software*; *Não homologado* fica em vermelho e *Precisa de instalação*, em âmbar;
- uma observação, se quiser.

**Mais detalhes:**

- A lista mostra as solicitações dos últimos 12 meses, da mais nova para a mais antiga, com filtro por professor e por bimestre e busca por item, UC ou turma. Cada pedido mostra a UC e os bimestres (ex.: *1º e 3º bimestres*, *Todos os bimestres*).
- **Planilha** baixa um .xlsx com as solicitações do filtro, uma linha por item, com as colunas Unidade Curricular, Bimestres, Categoria, Homologado e Precisa de instalação.
- **Importar CSV** cadastra vários itens de uma vez, por arquivo CSV ou lista colada (uma linha por item, como *10 cabos de rede*). Há um **modelo CSV** para baixar. Colunas reconhecidas: Professor, Unidade Curricular, Bimestres (*1, 3*, *1º e 2º* ou *Todos*), Categoria (Material ou Software), Item, Quantidade, Homologado e Precisa de instalação (Sim/Não, obrigatórios no software), Para quando (dd/mm/aaaa), Turma e Observação. Só a coluna Item é obrigatória: o professor, a UC e os bimestres que a linha não informar vêm da própria janela. O professor é achado pelo nome, sem diferenciar acentos ou maiúsculas. As linhas do mesmo professor, UC, bimestres, data, turma e observação viram uma solicitação (até 50 itens cada). A prévia mostra cada linha e o problema das que ficam de fora; só as certas são gravadas.
- Não há andamento (pendente, atendida...) e o estoque do Inventário não muda: a solicitação é só um registro.
- Quem pediu pode cancelar no mesmo dia; depois disso, só administradoras excluem.
- Quem não está logado vê só os nomes dos materiais do Inventário (função `materiais_inventario()`), sem sala, quantidade ou patrimônio.

## Inventário

A aba **Inventário** (menu lateral) aparece para qualquer conta logada: as administradoras e a conta temporária do inventário.

Como registrar um item:

1. Toque em **Falar** e descreva o item, por exemplo "dez cadeiras azuis de plástico". O texto transcrito aparece no campo **Descrição**.
2. Confira o texto. Para corrigir, toque nele e digite, ou use **Editar / Falar de novo**. Um número no começo da fala vira a quantidade: "dez cadeiras azuis" fica com quantidade 10 e descrição "Cadeiras azuis".
3. Ajuste a **Quantidade** com os botões **−** e **+**.
4. Escolha a **Sala/Local**, o **Tipo** (*Equipamento/Ferramenta* ou *Consumo*) e, se quiser, a **Categoria**. Salas e categorias são cadastradas e removidas na própria tela, nos botões **+ Sala** e **+ Categoria**, e valem para todos os aparelhos. Cada tipo tem as suas categorias.
5. Toque em **Salvar**. Sala, tipo, categoria e o seu nome continuam escolhidos para o próximo item.

Mais detalhes:

- **Seu nome:** várias pessoas usam a mesma conta ao mesmo tempo. O campo **Seu nome** fica guardado em cada aparelho e vai para a coluna *Responsável* da planilha.
- Na lista, cada item tem os botões **editar**, que carrega o item no formulário, e **remover**. O que outros aparelhos salvam aparece sozinho na lista.
- **Tabela completa** (ou **Tela cheia**, acima da lista) abre o inventário na tela inteira:
  - filtros por sala, tipo, categoria e responsável, além da busca;
  - colunas ordenáveis e escolhidas no botão **Colunas** (a *Fala original* e a *Conta que lançou* vêm escondidas);
  - totais do filtro, paginação de 100 a 1000 linhas e edição na própria linha (lápis ou clique duplo; Enter salva, Esc cancela);
  - modo **Resumo por sala**: um clique num item mostra os registros dele;
  - com filtro ativo, o botão baixa só os itens filtrados.
- **Baixar planilha** gera um `.xlsx` com todos os itens de todos os aparelhos, em três abas:
  - *Inventário*: um registro por linha, com sala, tipo, categoria, descrição, quantidade, responsável, data e a fala original.
  - *Resumo por sala*: o total de cada item em cada sala.
  - *Totais por sala*: uma linha por sala, com as unidades separadas por tipo.
- A voz usa o reconhecimento do navegador (Chrome no Android e no computador). Ela só funciona com a página aberta por um link **https**, como o GitHub Pages, e fora de iframe. Sem voz, dá para digitar a descrição.

### Conta temporária

A conta `inventario@example.com` tem acesso total ao inventário e, na Escala, só consulta, como quem não está logado.
Ela tem prazo, definido no bloco **CONTAS** do `schema.sql` (padrão: 31/01/2027). Depois do último dia, o login é recusado e o banco para de aceitar leitura e gravação do inventário por ela. Os itens lançados continuam salvos.
Para encerrar antes do prazo, use o trecho *ENCERRAR* no fim do `schema.sql`, ou apague a conta em **Authentication → Users**.

Os dados do inventário **não** são públicos: quem abre o link sem entrar não consegue ler a tabela nem pela API.
No modo navegador (sem Supabase), o inventário fica só no `localStorage`, e a conta temporária está em `ADMINS_LOCAIS` com o prazo em `expiraEm`.

## Tabelas

- **professores**: nome, disciplina, tipo (`Efetivo`, `Substituto`, `Horista`), carga (`25` ou `40`; ignorada para Horista)
- **turmas**: nome, turno (`Manhã`, `Tarde`, `Noite`), sala, professor (fica nulo se o professor for excluído), dias da semana (`0` = domingo … `6` = sábado), data de início e de fim
- **ausencias**: professor (apagada junto se o professor for excluído), período, turno (`Manhã`, `Tarde`, `Noite`, `Dia todo`), tipo, substituto (fica nulo se o substituto for excluído)
- **inventario**: sala/local, descrição, quantidade, tipo, categoria, responsável (nome digitado no aparelho), frase original, conta que lançou (preenchida pelo banco) e data
- **inventario_salas**: nomes de salas/locais (sem repetir, sem diferenciar maiúsculas)
- **inventario_categorias**: nome e tipo (`Equipamento/Ferramenta` ou `Consumo`)
- **reservas_notebooks**: professor (apagada junto se o professor for excluído), case, quantidade, se é a case inteira, dia e turno (`Manhã`, `Tarde`, `Noite`)
- **solicitacoes_materiais**: professor (apagada junto se o professor for excluído), unidade curricular, bimestres (`{1,3}`, de 1 a 4), para quando, turma ou finalidade, observação e data do pedido
- **solicitacoes_materiais_itens**: os itens de cada solicitação (nome, quantidade, categoria `Material` ou `Software` e, no software, `homologado` e `precisa_instalacao`), apagados junto com ela
