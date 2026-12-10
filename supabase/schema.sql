-- =============================================================================
-- Escala Docente — schema do banco no Supabase (Postgres)
--
-- Como usar:
--   Supabase > SQL Editor > New query > cole este arquivo inteiro > Run.
--   Pode ser executado de novo sem apagar dados (cria só o que faltar e
--   recria funções, gatilhos e policies).
--
-- Depois rode supabase/usuarios_admin.sql (cria as administradoras) e,
-- no index.html, preencha SUPABASE_URL e SUPABASE_ANON_KEY
-- (Supabase > Project Settings > API).
--
-- Tabelas:
--   professores  — corpo docente, vínculo e carga horária
--   turmas       — turmas, turno, dias de aula e período (início/fim)
--   ausencias    — faltas/folgas/atestados e o substituto de cada uma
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
-- do Supabase Auth com app_metadata.role = 'admin' (ver supabase/usuarios_admin.sql).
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

  foreach tabela in array array['professores', 'turmas', 'ausencias'] loop
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = tabela
    ) then
      execute format('alter publication supabase_realtime add table public.%I', tabela);
    end if;
  end loop;
end;
$$;
