-- =============================================================================
-- Escala Docente — TODO o banco no Supabase (Postgres), num arquivo só:
-- tabelas, permissões, tempo real e as contas de acesso.
--
-- Como usar:
--   1. No fim do arquivo (bloco CONTAS), troque as senhas TROQUE-... e, se
--      quiser, o prazo da conta do inventário.
--   2. Supabase > SQL Editor > New query > cole este arquivo inteiro > Run.
--   3. Não faça commit do arquivo com senha real (o repositório é público):
--      depois de rodar, volte os textos TROQUE-... antes de salvar no Git.
--
--   Pode ser executado de novo sem apagar dados: cria só o que faltar, recria
--   funções, gatilhos e policies, e NÃO troca a senha de quem já existe.
--   Conta nova com a senha ainda em TROQUE-... não é criada (aparece um aviso).
--
--   No index.html, SUPABASE_URL e SUPABASE_ANON_KEY vêm de
--   Supabase > Project Settings > API.
--
-- Tabelas:
--   professores            — corpo docente, vínculo e carga horária
--   turmas                 — turmas, turno, dias de aula e período (início/fim)
--   ausencias              — faltas/folgas/atestados e o substituto de cada uma
--   inventario             — itens do inventário (só contas logadas veem)
--   inventario_salas       — salas/locais cadastrados no inventário
--   inventario_categorias  — categorias por tipo (Equipamento/Ferramenta, Consumo)
--   reservas_notebooks     — reservas de notebooks das cases, por dia e turno
--   solicitacoes_materiais — pedidos de material dos professores (e _itens: os materiais)
-- =============================================================================


-- -----------------------------------------------------------------------------
-- PROFESSORES
-- -----------------------------------------------------------------------------
create table if not exists public.professores (
  id             bigint generated always as identity primary key,
  nome           text        not null,
  disciplina     text,
  tipo           text        not null default 'Efetivo',
  carga          smallint    not null default 40,
  criado_em      timestamptz not null default now(),
  atualizado_em  timestamptz not null default now(),

  constraint professores_nome_preenchido check (length(btrim(nome)) > 0),
  constraint professores_tipo_valido     check (tipo in ('Efetivo', 'Substituto', 'Horista')),
  constraint professores_carga_valida    check (carga in (25, 40))
);

comment on table  public.professores       is 'Corpo docente.';
comment on column public.professores.tipo  is 'Vínculo: Efetivo, Substituto ou Horista.';
comment on column public.professores.carga is 'Carga semanal em horas. 40 = 2 turnos/dia x 4h (8h/dia); 25 = 1 turno/dia x 5h (5h/dia). Para Horista é ignorada: a carga dele é a soma das aulas atribuídas (4h por turno).';


-- -----------------------------------------------------------------------------
-- TURMAS
-- -----------------------------------------------------------------------------
create table if not exists public.turmas (
  id             bigint generated always as identity primary key,
  nome           text        not null,
  turno          text        not null,
  sala           text,
  -- professor excluído: a turma fica "sem professor" (aparece nos avisos do app)
  professor_id   bigint      references public.professores (id) on delete set null,
  -- dias da semana com aula: 0 = domingo ... 6 = sábado
  dias_semana    smallint[]  not null default '{}',
  data_inicio    date        not null,
  data_fim       date        not null,
  criado_em      timestamptz not null default now(),
  atualizado_em  timestamptz not null default now(),

  constraint turmas_nome_preenchido check (length(btrim(nome)) > 0),
  constraint turmas_turno_valido    check (turno in ('Manhã', 'Tarde', 'Noite')),
  constraint turmas_dias_validos    check (
    cardinality(dias_semana) > 0
    and dias_semana <@ array[0, 1, 2, 3, 4, 5, 6]::smallint[]
  ),
  constraint turmas_periodo_valido  check (data_fim >= data_inicio)
);

comment on table  public.turmas             is 'Turmas e seus horários.';
comment on column public.turmas.dias_semana is 'Dias com aula: 0 = domingo, 1 = segunda ... 6 = sábado.';
comment on column public.turmas.data_fim    is 'Último dia de aula (inclusivo). Depois dele a turma não conta mais.';

create index if not exists turmas_professor_id_idx on public.turmas (professor_id);


-- -----------------------------------------------------------------------------
-- AUSÊNCIAS
-- -----------------------------------------------------------------------------
create table if not exists public.ausencias (
  id             bigint generated always as identity primary key,
  -- professor excluído: as ausências dele são apagadas junto
  professor_id   bigint      not null references public.professores (id) on delete cascade,
  data_inicio    date        not null,
  data_fim       date        not null,
  turno          text        not null,
  tipo           text        not null,
  -- substituto excluído: a ausência volta a ficar "sem substituto"
  substituto_id  bigint      references public.professores (id) on delete set null,
  criado_em      timestamptz not null default now(),
  atualizado_em  timestamptz not null default now(),

  constraint ausencias_periodo_valido      check (data_fim >= data_inicio),
  constraint ausencias_turno_valido        check (turno in ('Manhã', 'Tarde', 'Noite', 'Dia todo')),
  constraint ausencias_tipo_preenchido     check (length(btrim(tipo)) > 0),
  constraint ausencias_substituto_diferente check (substituto_id is null or substituto_id <> professor_id)
);

comment on table  public.ausencias      is 'Ausências de professores e quem os substitui.';
comment on column public.ausencias.tipo is 'Motivo, como aparece no app (hoje: Atestado, Folga, Viagem/Curso).';
comment on column public.ausencias.turno is 'Manhã, Tarde, Noite ou Dia todo.';

create index if not exists ausencias_professor_id_idx  on public.ausencias (professor_id);
create index if not exists ausencias_substituto_id_idx on public.ausencias (substituto_id);
create index if not exists ausencias_periodo_idx       on public.ausencias (data_inicio, data_fim);


-- -----------------------------------------------------------------------------
-- atualizado_em automático
-- -----------------------------------------------------------------------------
create or replace function public.definir_atualizado_em()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.atualizado_em := now();
  return new;
end;
$$;

drop trigger if exists professores_atualizado_em on public.professores;
create trigger professores_atualizado_em
  before update on public.professores
  for each row execute function public.definir_atualizado_em();

drop trigger if exists turmas_atualizado_em on public.turmas;
create trigger turmas_atualizado_em
  before update on public.turmas
  for each row execute function public.definir_atualizado_em();

drop trigger if exists ausencias_atualizado_em on public.ausencias;
create trigger ausencias_atualizado_em
  before update on public.ausencias
  for each row execute function public.definir_atualizado_em();


-- -----------------------------------------------------------------------------
-- PERMISSÕES E SEGURANÇA (RLS)
--
-- Leitura: qualquer pessoa com o link (chave anon) vê a escala.
-- Inclusão, edição e exclusão: só administradoras logadas, isto é, usuárias
-- do Supabase Auth com app_metadata.role = 'admin' (ver bloco CONTAS no fim).
-- O app_metadata só muda por SQL ou pelo painel do Supabase, nunca pelo navegador.
-- -----------------------------------------------------------------------------
alter table public.professores enable row level security;
alter table public.turmas      enable row level security;
alter table public.ausencias   enable row level security;

-- true se quem faz a requisição é uma administradora logada
create or replace function public.eh_admin()
returns boolean
language sql
stable
set search_path = ''
as $$
  select coalesce((auth.jwt() -> 'app_metadata' ->> 'role') = 'admin', false);
$$;

revoke insert, update, delete on public.professores, public.turmas, public.ausencias from anon;
revoke usage on sequence public.professores_id_seq, public.turmas_id_seq, public.ausencias_id_seq from anon;
grant select on public.professores, public.turmas, public.ausencias to anon, authenticated;
grant insert, update, delete on public.professores, public.turmas, public.ausencias to authenticated;
grant usage, select on sequence public.professores_id_seq, public.turmas_id_seq, public.ausencias_id_seq
  to authenticated;

-- professores
drop policy if exists "professores: leitura"  on public.professores;
drop policy if exists "professores: inclusão" on public.professores;
drop policy if exists "professores: edição"   on public.professores;
drop policy if exists "professores: exclusão" on public.professores;
create policy "professores: leitura"  on public.professores for select to anon, authenticated using (true);
create policy "professores: inclusão" on public.professores for insert to authenticated with check (public.eh_admin());
create policy "professores: edição"   on public.professores for update to authenticated using (public.eh_admin()) with check (public.eh_admin());
create policy "professores: exclusão" on public.professores for delete to authenticated using (public.eh_admin());

-- turmas
drop policy if exists "turmas: leitura"  on public.turmas;
drop policy if exists "turmas: inclusão" on public.turmas;
drop policy if exists "turmas: edição"   on public.turmas;
drop policy if exists "turmas: exclusão" on public.turmas;
create policy "turmas: leitura"  on public.turmas for select to anon, authenticated using (true);
create policy "turmas: inclusão" on public.turmas for insert to authenticated with check (public.eh_admin());
create policy "turmas: edição"   on public.turmas for update to authenticated using (public.eh_admin()) with check (public.eh_admin());
create policy "turmas: exclusão" on public.turmas for delete to authenticated using (public.eh_admin());

-- ausências
drop policy if exists "ausencias: leitura"  on public.ausencias;
drop policy if exists "ausencias: inclusão" on public.ausencias;
drop policy if exists "ausencias: edição"   on public.ausencias;
drop policy if exists "ausencias: exclusão" on public.ausencias;
create policy "ausencias: leitura"  on public.ausencias for select to anon, authenticated using (true);
create policy "ausencias: inclusão" on public.ausencias for insert to authenticated with check (public.eh_admin());
create policy "ausencias: edição"   on public.ausencias for update to authenticated using (public.eh_admin()) with check (public.eh_admin());
create policy "ausencias: exclusão" on public.ausencias for delete to authenticated using (public.eh_admin());


-- -----------------------------------------------------------------------------
-- INVENTÁRIO
-- Itens lançados na aba Inventário (por voz ou digitados).
-- Só contas logadas leem e gravam: administradoras e a conta temporária
-- (app_metadata.role = 'inventario', válida até app_metadata.expira_em).
-- Quem abre o link sem entrar não vê nada desta tabela.
-- -----------------------------------------------------------------------------
create table if not exists public.inventario (
  id              bigint generated always as identity primary key,
  local           text        not null default '',
  item            text        not null,
  quantidade      integer     not null default 1,
  patrimonio      text,
  estado          text,
  fala            text,
  registrado_por  text        not null default coalesce(auth.jwt() ->> 'email', ''),
  criado_em       timestamptz not null default now(),
  atualizado_em   timestamptz not null default now(),

  constraint inventario_item_preenchido check (length(btrim(item)) > 0),
  constraint inventario_quantidade_valida check (quantidade >= 0)
);

-- colunas do formulário por voz (add column: funciona também em banco já criado)
alter table public.inventario add column if not exists tipo        text;
alter table public.inventario add column if not exists categoria   text;
alter table public.inventario add column if not exists responsavel text;
alter table public.inventario drop constraint if exists inventario_tipo_valido;
alter table public.inventario add constraint inventario_tipo_valido
  check (tipo is null or tipo in ('Equipamento/Ferramenta', 'Consumo'));

comment on table  public.inventario                is 'Inventário de bens por local.';
comment on column public.inventario.item           is 'Descrição do item (transcrita da fala e conferida pela pessoa).';
comment on column public.inventario.tipo           is 'Equipamento/Ferramenta ou Consumo.';
comment on column public.inventario.categoria      is 'Nome da categoria (copiado de inventario_categorias na hora de salvar).';
comment on column public.inventario.responsavel    is 'Nome digitado no aparelho: várias pessoas usam a mesma conta.';
comment on column public.inventario.fala           is 'Frase original falada ou digitada que gerou o item.';
comment on column public.inventario.registrado_por is 'E-mail de quem lançou (preenchido pelo banco).';

create index if not exists inventario_local_idx on public.inventario (local);

drop trigger if exists inventario_atualizado_em on public.inventario;
create trigger inventario_atualizado_em
  before update on public.inventario
  for each row execute function public.definir_atualizado_em();

-- true para administradora ou conta do inventário dentro do prazo
-- (expira_em = último dia de acesso, AAAA-MM-DD, no horário de Brasília)
create or replace function public.pode_inventariar()
returns boolean
language sql
stable
set search_path = ''
as $$
  select coalesce(
    (auth.jwt() -> 'app_metadata' ->> 'role') = 'admin'
    or (
      (auth.jwt() -> 'app_metadata' ->> 'role') = 'inventario'
      and (
        coalesce(auth.jwt() -> 'app_metadata' ->> 'expira_em', '') = ''
        or (now() at time zone 'America/Sao_Paulo')::date
           <= left(auth.jwt() -> 'app_metadata' ->> 'expira_em', 10)::date
      )
    ),
    false);
$$;

alter table public.inventario enable row level security;

revoke all on public.inventario from anon;
revoke usage on sequence public.inventario_id_seq from anon;
grant select, insert, update, delete on public.inventario to authenticated;
grant usage, select on sequence public.inventario_id_seq to authenticated;

drop policy if exists "inventario: leitura"  on public.inventario;
drop policy if exists "inventario: inclusão" on public.inventario;
drop policy if exists "inventario: edição"   on public.inventario;
drop policy if exists "inventario: exclusão" on public.inventario;
create policy "inventario: leitura"  on public.inventario for select to authenticated using (public.pode_inventariar());
create policy "inventario: inclusão" on public.inventario for insert to authenticated with check (public.pode_inventariar());
create policy "inventario: edição"   on public.inventario for update to authenticated using (public.pode_inventariar()) with check (public.pode_inventariar());
create policy "inventario: exclusão" on public.inventario for delete to authenticated using (public.pode_inventariar());

-- Salas/locais e categorias cadastradas na própria tela do inventário.
-- Os itens guardam o NOME (texto), então remover um cadastro não altera itens já salvos.
-- Nome repetido é barrado sem diferenciar maiúsculas (dois aparelhos cadastrando ao mesmo tempo).
create table if not exists public.inventario_salas (
  id         bigint generated always as identity primary key,
  nome       text        not null,
  criado_em  timestamptz not null default now(),
  constraint inventario_salas_nome_preenchido check (length(btrim(nome)) > 0)
);
create unique index if not exists inventario_salas_nome_unico on public.inventario_salas (lower(btrim(nome)));

create table if not exists public.inventario_categorias (
  id         bigint generated always as identity primary key,
  nome       text        not null,
  tipo       text        not null,
  criado_em  timestamptz not null default now(),
  constraint inventario_categorias_nome_preenchido check (length(btrim(nome)) > 0),
  constraint inventario_categorias_tipo_valido check (tipo in ('Equipamento/Ferramenta', 'Consumo'))
);
create unique index if not exists inventario_categorias_nome_unico on public.inventario_categorias (tipo, lower(btrim(nome)));

comment on table public.inventario_salas      is 'Salas/locais cadastrados no inventário.';
comment on table public.inventario_categorias is 'Categorias de item, separadas por tipo (Equipamento/Ferramenta ou Consumo).';

alter table public.inventario_salas      enable row level security;
alter table public.inventario_categorias enable row level security;

revoke all on public.inventario_salas, public.inventario_categorias from anon;
revoke usage on sequence public.inventario_salas_id_seq, public.inventario_categorias_id_seq from anon;
grant select, insert, update, delete on public.inventario_salas, public.inventario_categorias to authenticated;
grant usage, select on sequence public.inventario_salas_id_seq, public.inventario_categorias_id_seq to authenticated;

drop policy if exists "inventario_salas: acesso" on public.inventario_salas;
create policy "inventario_salas: acesso" on public.inventario_salas for all to authenticated
  using (public.pode_inventariar()) with check (public.pode_inventariar());

drop policy if exists "inventario_categorias: acesso" on public.inventario_categorias;
create policy "inventario_categorias: acesso" on public.inventario_categorias for all to authenticated
  using (public.pode_inventariar()) with check (public.pode_inventariar());


-- -----------------------------------------------------------------------------
-- NOTEBOOKS (reservas)
-- As cases e quantos notebooks cada uma tem vêm do inventário:
--   notebook = item cuja descrição (ou categoria) começa com "Notebook";
--   case     = a Sala/Local do item (ex.: "Case 1");
--   total    = soma das quantidades desses itens na case.
-- Qualquer pessoa com o link reserva (escolhe o nome na lista de professores) e
-- cancela reservas de hoje em diante; reservas de dias passados só administradoras
-- removem. Reservar e editar passam pela função salvar_reserva_notebook, que
-- impede reservar mais notebooks do que a case tem e junta as reservas repetidas.
-- -----------------------------------------------------------------------------
create table if not exists public.reservas_notebooks (
  id            bigint generated always as identity primary key,
  -- professor excluído: as reservas dele são apagadas junto
  professor_id  bigint      not null references public.professores (id) on delete cascade,
  case_nome     text        not null,
  quantidade    integer     not null,
  case_inteira  boolean     not null default false,
  data          date        not null,
  turno         text        not null,
  criado_em     timestamptz not null default now(),

  constraint reservas_notebooks_case_preenchida check (length(btrim(case_nome)) > 0),
  constraint reservas_notebooks_quantidade_valida check (quantidade >= 1),
  constraint reservas_notebooks_turno_valido check (turno in ('Manhã', 'Tarde', 'Noite'))
);

comment on table  public.reservas_notebooks              is 'Reservas de notebooks por dia e turno.';
comment on column public.reservas_notebooks.case_nome    is 'Nome da case = Sala/Local dos notebooks no inventário.';
comment on column public.reservas_notebooks.case_inteira is 'true = a case toda (quantidade = todos os notebooks dela no momento da reserva).';

create index if not exists reservas_notebooks_dia_idx on public.reservas_notebooks (data, turno, case_nome);
create index if not exists reservas_notebooks_professor_idx on public.reservas_notebooks (professor_id);

-- Cases com notebooks e o total de cada uma. Roda com as permissões do dono para
-- quem não entrou na conta ver só esses totais, sem abrir o inventário.
create or replace function public.cases_notebooks()
returns table (case_nome text, quantidade bigint)
language sql
stable
security definer
set search_path = ''
as $$
  select btrim(i.local), sum(i.quantidade)::bigint
  from public.inventario i
  where btrim(i.local) <> ''
    and (btrim(i.item) ilike 'notebook%' or btrim(coalesce(i.categoria, '')) ilike 'notebook%')
  group by btrim(i.local)
  having sum(i.quantidade) > 0;
$$;

revoke all on function public.cases_notebooks() from public;
grant execute on function public.cases_notebooks() to anon, authenticated;

-- Uma reserva só por professor, case, dia e turno: se a pessoa reservar de novo
-- (ou editar uma reserva para cair onde já tem outra), as quantidades se somam.
-- Primeiro junta as repetidas que já existam (na de id menor), depois trava no índice.
with grupos as (
  select min(id) as manter, sum(quantidade)::integer as total, bool_or(case_inteira) as inteira,
         professor_id, case_nome, data, turno
  from public.reservas_notebooks
  group by professor_id, case_nome, data, turno
  having count(*) > 1
), somadas as (
  update public.reservas_notebooks r
  set quantidade = g.total, case_inteira = g.inteira
  from grupos g
  where r.id = g.manter
  returning r.id
)
delete from public.reservas_notebooks r
using grupos g
where r.professor_id = g.professor_id and r.case_nome = g.case_nome
  and r.data = g.data and r.turno = g.turno and r.id <> g.manter;

create unique index if not exists reservas_notebooks_unica_idx
  on public.reservas_notebooks (professor_id, case_nome, data, turno);

-- Cria (p_id nulo) ou edita (p_id = a reserva) uma reserva, conferindo: dia não
-- passado, case existente e notebooks livres. Se o professor já tem reserva na
-- mesma case, dia e turno, soma nela em vez de criar outra (e, na edição, apaga a
-- que foi editada). A trava (advisory lock) faz duas gravações simultâneas da
-- mesma case/dia/turno serem conferidas uma depois da outra.
-- Devolve { id: reserva que ficou, unificada: true se somou numa que já existia }.
drop trigger if exists reservas_notebooks_conferir on public.reservas_notebooks;
drop function if exists public.conferir_reserva_notebook();

create or replace function public.salvar_reserva_notebook(
  p_id           bigint,
  p_professor_id bigint,
  p_case_nome    text,
  p_quantidade   integer,
  p_case_inteira boolean,
  p_data         date,
  p_turno        text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  hoje       date := (now() at time zone 'America/Sao_Paulo')::date;
  atual      public.reservas_notebooks;
  outra      public.reservas_notebooks;
  tem_outra  boolean;
  capacidade bigint;
  ocupados   bigint;
  qtd        integer;
  inteira    boolean := coalesce(p_case_inteira, false);
  novo_id    bigint;
begin
  p_case_nome := btrim(coalesce(p_case_nome, ''));
  if p_turno is null or p_turno not in ('Manhã', 'Tarde', 'Noite') then
    raise exception 'Turno inválido.';
  end if;
  if p_data is null or p_data < hoje then
    raise exception 'Esse dia já passou.';
  end if;
  if not exists (select 1 from public.professores p where p.id = p_professor_id) then
    raise exception 'Professor não encontrado.';
  end if;

  if p_id is not null then
    select * into atual from public.reservas_notebooks r where r.id = p_id for update;
    if not found then
      raise exception 'A reserva não existe mais (alguém a cancelou).';
    end if;
    if atual.data < hoje then
      raise exception 'Reservas de dias passados não podem ser alteradas.';
    end if;
  end if;

  perform pg_advisory_xact_lock(hashtext(p_case_nome || '|' || p_data::text || '|' || p_turno));

  select c.quantidade into capacidade from public.cases_notebooks() c where c.case_nome = p_case_nome;
  if capacidade is null then
    raise exception 'A case "%" não tem notebooks no inventário.', p_case_nome;
  end if;

  -- outra reserva do mesmo professor na mesma case, dia e turno
  select * into outra from public.reservas_notebooks r
  where r.professor_id = p_professor_id and r.case_nome = p_case_nome
    and r.data = p_data and r.turno = p_turno and r.id is distinct from p_id
  for update;
  tem_outra := found;

  qtd := case when inteira then capacidade else p_quantidade end;
  if qtd is null or qtd < 1 then
    raise exception 'Quantidade inválida.';
  end if;
  if tem_outra then
    inteira := inteira or outra.case_inteira;
    qtd := case when inteira then capacidade else qtd + outra.quantidade end;
  end if;

  -- o que os outros professores já reservaram nessa case, dia e turno
  select coalesce(sum(r.quantidade), 0) into ocupados
  from public.reservas_notebooks r
  where r.case_nome = p_case_nome and r.data = p_data and r.turno = p_turno
    and r.id is distinct from p_id and r.id is distinct from outra.id;

  if ocupados + qtd > capacidade then
    raise exception 'Só há % notebook(s) livre(s) na % nesse dia e turno.',
      greatest(capacidade - ocupados - coalesce(outra.quantidade, 0), 0), p_case_nome;
  end if;

  if tem_outra then
    update public.reservas_notebooks set quantidade = qtd, case_inteira = inteira where id = outra.id;
    if p_id is not null then
      delete from public.reservas_notebooks where id = p_id;
    end if;
    novo_id := outra.id;
  elsif p_id is not null then
    update public.reservas_notebooks
    set professor_id = p_professor_id, case_nome = p_case_nome, quantidade = qtd,
        case_inteira = inteira, data = p_data, turno = p_turno
    where id = p_id;
    novo_id := p_id;
  else
    insert into public.reservas_notebooks (professor_id, case_nome, quantidade, case_inteira, data, turno)
    values (p_professor_id, p_case_nome, qtd, inteira, p_data, p_turno)
    returning id into novo_id;
  end if;

  return jsonb_build_object('id', novo_id, 'unificada', tem_outra);
end;
$$;

revoke all on function public.salvar_reserva_notebook(bigint, bigint, text, integer, boolean, date, text) from public;
grant execute on function public.salvar_reserva_notebook(bigint, bigint, text, integer, boolean, date, text) to anon, authenticated;

alter table public.reservas_notebooks enable row level security;

-- Criar e editar só pela função salvar_reserva_notebook (que confere e unifica);
-- direto na tabela, só leitura e cancelamento.
grant select, delete on public.reservas_notebooks to anon, authenticated;
revoke insert, update on public.reservas_notebooks from anon, authenticated;
grant usage, select on sequence public.reservas_notebooks_id_seq to anon, authenticated;

drop policy if exists "reservas_notebooks: leitura"      on public.reservas_notebooks;
drop policy if exists "reservas_notebooks: inclusão"     on public.reservas_notebooks;
drop policy if exists "reservas_notebooks: cancelamento" on public.reservas_notebooks;
create policy "reservas_notebooks: leitura"  on public.reservas_notebooks for select to anon, authenticated using (true);
create policy "reservas_notebooks: cancelamento" on public.reservas_notebooks for delete to anon, authenticated
  using (data >= (now() at time zone 'America/Sao_Paulo')::date or public.eh_admin());


-- -----------------------------------------------------------------------------
-- SOLICITAÇÃO DE MATERIAIS
-- Qualquer pessoa com o link pede materiais (escolhe o nome na lista de
-- professores). Cada pedido tem um ou mais itens: um material do Inventário ou
-- digitado, e a quantidade. Não há andamento (status) nem baixa no estoque.
-- Quem pediu cancela no mesmo dia; depois disso, só administradoras excluem.
-- -----------------------------------------------------------------------------
create table if not exists public.solicitacoes_materiais (
  id            bigint generated always as identity primary key,
  -- professor excluído: os pedidos dele são apagados junto
  professor_id  bigint      not null references public.professores (id) on delete cascade,
  data_uso      date,
  turma         text,
  observacao    text,
  criado_em     timestamptz not null default now()
);

create table if not exists public.solicitacoes_materiais_itens (
  id              bigint generated always as identity primary key,
  solicitacao_id  bigint  not null references public.solicitacoes_materiais (id) on delete cascade,
  material        text    not null,
  quantidade      integer not null,

  constraint solicitacoes_itens_material_preenchido check (length(btrim(material)) between 1 and 200),
  constraint solicitacoes_itens_quantidade_valida check (quantidade between 1 and 100000)
);

-- Categoria de cada item: Material ou Software. Software diz também se é homologado e se
-- precisa de instalação (os dois obrigatórios); material não usa esses campos.
alter table public.solicitacoes_materiais_itens add column if not exists categoria          text not null default 'Material';
alter table public.solicitacoes_materiais_itens add column if not exists homologado         boolean;
alter table public.solicitacoes_materiais_itens add column if not exists precisa_instalacao boolean;
alter table public.solicitacoes_materiais_itens drop constraint if exists solicitacoes_itens_categoria_valida;
alter table public.solicitacoes_materiais_itens add constraint solicitacoes_itens_categoria_valida check (
  (categoria = 'Material' and homologado is null and precisa_instalacao is null)
  or (categoria = 'Software' and homologado is not null and precisa_instalacao is not null)
);

-- Unidade curricular e bimestres em que o pedido será usado (um ou mais, de 1 a 4).
-- Obrigatórios nos pedidos novos (a função abaixo confere); pedidos antigos ficam vazios.
alter table public.solicitacoes_materiais add column if not exists unidade_curricular text;
alter table public.solicitacoes_materiais add column if not exists bimestres          smallint[];
alter table public.solicitacoes_materiais drop constraint if exists solicitacoes_materiais_bimestres_validos;
alter table public.solicitacoes_materiais add constraint solicitacoes_materiais_bimestres_validos check (
  bimestres is null or (cardinality(bimestres) between 1 and 4 and bimestres <@ array[1, 2, 3, 4]::smallint[])
);

comment on table  public.solicitacoes_materiais          is 'Pedidos de material feitos pelos professores.';
comment on column public.solicitacoes_materiais.unidade_curricular is 'Unidade curricular em que o material será usado.';
comment on column public.solicitacoes_materiais.bimestres          is 'Bimestres (1 a 4) em que geralmente será usado; os quatro = o ano todo.';
comment on column public.solicitacoes_materiais.data_uso is 'Para quando o material é necessário (opcional).';
comment on column public.solicitacoes_materiais.turma    is 'Turma ou finalidade (opcional), como texto.';
comment on table  public.solicitacoes_materiais_itens    is 'Itens de cada pedido de material.';
comment on column public.solicitacoes_materiais_itens.categoria          is 'Material ou Software.';
comment on column public.solicitacoes_materiais_itens.homologado         is 'Software: se é homologado (só para Software).';
comment on column public.solicitacoes_materiais_itens.precisa_instalacao is 'Software: se precisa de instalação (só para Software).';

create index if not exists solicitacoes_materiais_criado_idx on public.solicitacoes_materiais (criado_em);
create index if not exists solicitacoes_materiais_professor_idx on public.solicitacoes_materiais (professor_id);
create index if not exists solicitacoes_materiais_itens_pedido_idx on public.solicitacoes_materiais_itens (solicitacao_id);

-- Nomes dos materiais do Inventário, para sugerir no pedido. Roda com as permissões
-- do dono para quem não entrou na conta ver só os nomes (sem local, quantidade ou patrimônio).
create or replace function public.materiais_inventario()
returns table (material text, tipo text)
language sql
stable
security definer
set search_path = ''
as $$
  select distinct on (lower(btrim(i.item))) btrim(i.item), coalesce(i.tipo, '')
  from public.inventario i
  where btrim(i.item) <> ''
  order by lower(btrim(i.item)), i.tipo;
$$;

revoke all on function public.materiais_inventario() from public;
grant execute on function public.materiais_inventario() to anon, authenticated;

-- Grava o pedido e os itens de uma vez. p_itens = [{ "material": "...", "quantidade": 2,
--   "categoria": "Material" | "Software", "homologado": true/false, "precisa_instalacao": true/false }, ...]
-- (homologado e precisa_instalacao só para Software, e aí são obrigatórios).
-- p_unidade_curricular e p_bimestres (1 a 4, um ou mais) são obrigatórios.
-- Devolve o id do pedido.
drop function if exists public.criar_solicitacao_materiais(bigint, date, text, text, jsonb); -- versão sem UC/bimestres
create or replace function public.criar_solicitacao_materiais(
  p_professor_id       bigint,
  p_data_uso           date,
  p_turma              text,
  p_observacao         text,
  p_itens              jsonb,
  p_unidade_curricular text,
  p_bimestres          smallint[]
)
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  novo_id bigint;
  item    jsonb;
begin
  if not exists (select 1 from public.professores p where p.id = p_professor_id) then
    raise exception 'Professor não encontrado.';
  end if;
  if p_itens is null or jsonb_typeof(p_itens) <> 'array' or jsonb_array_length(p_itens) = 0 then
    raise exception 'Inclua pelo menos um material.';
  end if;
  if jsonb_array_length(p_itens) > 50 then
    raise exception 'No máximo 50 materiais por pedido.';
  end if;
  if p_data_uso is not null and p_data_uso < (now() at time zone 'America/Sao_Paulo')::date then
    raise exception 'A data de uso já passou.';
  end if;
  if length(btrim(coalesce(p_unidade_curricular, ''))) = 0 then
    raise exception 'Informe a unidade curricular.';
  end if;
  if p_bimestres is null or cardinality(p_bimestres) = 0 or not (p_bimestres <@ array[1, 2, 3, 4]::smallint[]) then
    raise exception 'Escolha pelo menos um bimestre (1º a 4º).';
  end if;

  insert into public.solicitacoes_materiais (professor_id, data_uso, turma, observacao, unidade_curricular, bimestres)
  values (p_professor_id, p_data_uso,
          nullif(left(btrim(coalesce(p_turma, '')), 120), ''),
          nullif(left(btrim(coalesce(p_observacao, '')), 1000), ''),
          left(btrim(p_unidade_curricular), 150),
          (select array_agg(distinct b order by b) from unnest(p_bimestres) b))
  returning id into novo_id;

  for item in select * from jsonb_array_elements(p_itens) loop
    if coalesce(item ->> 'categoria', 'Material') not in ('Material', 'Software') then
      raise exception 'Categoria inválida: %.', item ->> 'categoria';
    end if;
    if item ->> 'categoria' = 'Software'
       and (jsonb_typeof(item -> 'homologado') is distinct from 'boolean'
            or jsonb_typeof(item -> 'precisa_instalacao') is distinct from 'boolean') then
      raise exception 'Para o software "%", informe se é homologado e se precisa de instalação.', btrim(item ->> 'material');
    end if;
    insert into public.solicitacoes_materiais_itens (solicitacao_id, material, quantidade, categoria, homologado, precisa_instalacao)
    values (
      novo_id, btrim(item ->> 'material'), (item ->> 'quantidade')::integer,
      coalesce(item ->> 'categoria', 'Material'),
      case when item ->> 'categoria' = 'Software' then (item ->> 'homologado')::boolean end,
      case when item ->> 'categoria' = 'Software' then (item ->> 'precisa_instalacao')::boolean end
    );
  end loop;

  return novo_id;
end;
$$;

revoke all on function public.criar_solicitacao_materiais(bigint, date, text, text, jsonb, text, smallint[]) from public;
grant execute on function public.criar_solicitacao_materiais(bigint, date, text, text, jsonb, text, smallint[]) to anon, authenticated;

alter table public.solicitacoes_materiais       enable row level security;
alter table public.solicitacoes_materiais_itens enable row level security;

-- Criar só pela função acima; direto nas tabelas, leitura e cancelamento
-- (os itens saem junto com o pedido).
grant select, delete on public.solicitacoes_materiais to anon, authenticated;
grant select on public.solicitacoes_materiais_itens to anon, authenticated;
revoke insert, update on public.solicitacoes_materiais from anon, authenticated;
revoke insert, update, delete on public.solicitacoes_materiais_itens from anon, authenticated;

drop policy if exists "solicitacoes_materiais: leitura"      on public.solicitacoes_materiais;
drop policy if exists "solicitacoes_materiais: cancelamento" on public.solicitacoes_materiais;
drop policy if exists "solicitacoes_materiais_itens: leitura" on public.solicitacoes_materiais_itens;
create policy "solicitacoes_materiais: leitura" on public.solicitacoes_materiais for select to anon, authenticated using (true);
create policy "solicitacoes_materiais: cancelamento" on public.solicitacoes_materiais for delete to anon, authenticated
  using ((criado_em at time zone 'America/Sao_Paulo')::date = (now() at time zone 'America/Sao_Paulo')::date or public.eh_admin());
create policy "solicitacoes_materiais_itens: leitura" on public.solicitacoes_materiais_itens for select to anon, authenticated using (true);


-- -----------------------------------------------------------------------------
-- TEMPO REAL
-- Quando alguém altera uma tabela, as outras telas abertas se atualizam sozinhas.
-- -----------------------------------------------------------------------------
do $$
declare
  tabela text;
begin
  if not exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    create publication supabase_realtime;
  end if;

  foreach tabela in array array['professores', 'turmas', 'ausencias', 'inventario', 'inventario_salas', 'inventario_categorias', 'reservas_notebooks', 'solicitacoes_materiais', 'solicitacoes_materiais_itens'] loop
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = tabela
    ) then
      execute format('alter publication supabase_realtime add table public.%I', tabela);
    end if;
  end loop;
end;
$$;



-- =============================================================================
-- CONTAS (Supabase Auth)
--
--   admin       — Rosileia e Adriele: acesso total (escala e inventário).
--   inventario  — conta TEMPORÁRIA, usada por várias pessoas ao mesmo tempo:
--                 acesso total à aba Inventário; na Escala só consulta.
--                 Depois do último dia (expira_em), o login é recusado e o banco
--                 deixa de aceitar a conta. Os itens lançados continuam salvos.
--   so_inventario — marcação opcional (app_metadata.so_inventario = true) numa conta
--                 'inventario': o site esconde a Escala e ela usa só a aba Inventário.
--                 Ver supabase/usuarios_admin.sql (conta admin@example.com).
--
-- Troque as senhas abaixo antes de rodar. Quem já existe não tem a senha
-- trocada; só recebe de novo o papel, o nome e o prazo.
-- Trocar senha depois: Authentication > Users > (conta) > definir nova senha.
-- Desative cadastros públicos em Authentication > Sign In / Providers >
-- Allow new users to sign up.
-- =============================================================================

create extension if not exists pgcrypto with schema extensions;

do $$
declare
  conta record;
  novo_id uuid;
begin
  for conta in
    select * from (values
      -- e-mail                     nome                        papel         senha inicial                  último dia de acesso
      ('rosileia@example.com',      'Rosileia',                 'admin',      'TROQUE-SENHA-ROSILEIA',       null),
      ('adriele@example.com',       'Adriele',                  'admin',      'TROQUE-SENHA-ADRIELE',        null),
      ('inventario@example.com',    'Inventário (temporário)',  'inventario', 'TROQUE-SENHA-INVENTARIO',     '2027-01-31')
    ) as t(email, nome, papel, senha, expira_em)
  loop
    if not exists (select 1 from auth.users u where u.email = conta.email) then
      if conta.senha like 'TROQUE-%' then
        raise notice 'Conta % NÃO criada: troque a senha TROQUE-... no bloco CONTAS e rode de novo.', conta.email;
        continue;
      end if;

      novo_id := gen_random_uuid();

      insert into auth.users (
        instance_id, id, aud, role, email, encrypted_password,
        email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
        created_at, updated_at,
        confirmation_token, recovery_token, email_change, email_change_token_new
      ) values (
        '00000000-0000-0000-0000-000000000000', novo_id, 'authenticated', 'authenticated',
        conta.email, extensions.crypt(conta.senha, extensions.gen_salt('bf')),
        now(),
        jsonb_build_object('provider', 'email', 'providers', jsonb_build_array('email')),
        '{}'::jsonb,
        now(), now(),
        '', '', '', ''
      );

      insert into auth.identities (
        id, user_id, provider_id, provider, identity_data,
        last_sign_in_at, created_at, updated_at
      ) values (
        gen_random_uuid(), novo_id, novo_id::text, 'email',
        jsonb_build_object('sub', novo_id::text, 'email', conta.email, 'email_verified', true),
        now(), now(), now()
      );
    end if;

    -- papel, nome e prazo (também para quem já existia)
    update auth.users u
    set raw_app_meta_data = (coalesce(u.raw_app_meta_data, '{}'::jsonb) - 'expira_em')
          || jsonb_build_object('role', conta.papel)
          || case when conta.expira_em is null then '{}'::jsonb
                  else jsonb_build_object('expira_em', conta.expira_em) end,
        raw_user_meta_data = coalesce(u.raw_user_meta_data, '{}'::jsonb) || jsonb_build_object('nome', conta.nome)
    where u.email = conta.email;
  end loop;
end;
$$;

-- Conferência: lista as contas com papel e prazo
select email,
       raw_app_meta_data ->> 'role'      as papel,
       raw_app_meta_data ->> 'expira_em' as expira_em,
       raw_user_meta_data ->> 'nome'     as nome
from auth.users
where raw_app_meta_data ->> 'role' in ('admin', 'inventario')
order by 2, 1;

-- -----------------------------------------------------------------------------
-- ENCERRAR A CONTA DO INVENTÁRIO ANTES DO PRAZO (opcional)
-- Descomente e rode só estas linhas. Os itens lançados continuam salvos.
-- Sessões já abertas perdem o acesso em até 1 hora (validade do token);
-- para cortar na hora, apague a conta em Authentication > Users.
-- -----------------------------------------------------------------------------
-- update auth.users
-- set raw_app_meta_data = raw_app_meta_data - 'role'
-- where email = 'inventario@example.com';
