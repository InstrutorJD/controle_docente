-- =============================================================================
-- Escala Docente — cria as administradoras no Supabase Auth
--
-- Como usar: Supabase > SQL Editor > New query > cole este arquivo > Run.
-- Rode DEPOIS do schema.sql. Pode rodar de novo: quem já existe não é recriado,
-- só recebe o papel de admin (a senha não é alterada).
--
-- ANTES DE RODAR: troque TROQUE-ESTA-SENHA abaixo pela senha inicial desejada.
-- Não faça commit do arquivo com a senha real (o repositório é público).
-- Troque depois em Authentication > Users > (usuária) > Send password recovery,
-- ou definindo uma nova senha pelo painel.
--
-- Alternativa sem SQL: Authentication > Users > Add user > Create new user
-- (marque "Auto Confirm User") e depois rode só o bloco "PAPEL DE ADMIN" abaixo.
-- =============================================================================

create extension if not exists pgcrypto with schema extensions;

do $$
declare
  admin record;
  novo_id uuid;
begin
  for admin in
    select * from (values
      ('rosileia@example.com', 'Rosileia'),
      ('adriele@example.com',  'Adriele')
    ) as t(email, nome)
  loop
    if not exists (select 1 from auth.users where email = admin.email) then
      novo_id := gen_random_uuid();

      insert into auth.users (
        instance_id, id, aud, role, email, encrypted_password,
        email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
        created_at, updated_at,
        confirmation_token, recovery_token, email_change, email_change_token_new
      ) values (
        '00000000-0000-0000-0000-000000000000', novo_id, 'authenticated', 'authenticated',
        admin.email, extensions.crypt('TROQUE-ESTA-SENHA', extensions.gen_salt('bf')),
        now(),
        jsonb_build_object('provider', 'email', 'providers', jsonb_build_array('email'), 'role', 'admin'),
        jsonb_build_object('nome', admin.nome),
        now(), now(),
        '', '', '', ''
      );

      insert into auth.identities (
        id, user_id, provider_id, provider, identity_data,
        last_sign_in_at, created_at, updated_at
      ) values (
        gen_random_uuid(), novo_id, novo_id::text, 'email',
        jsonb_build_object('sub', novo_id::text, 'email', admin.email, 'email_verified', true),
        now(), now(), now()
      );
    end if;
  end loop;
end;
$$;

-- PAPEL DE ADMIN (garante o papel e o nome mesmo para quem já existia)
update auth.users
set raw_app_meta_data = coalesce(raw_app_meta_data, '{}'::jsonb) || '{"role": "admin"}'::jsonb,
    raw_user_meta_data = coalesce(raw_user_meta_data, '{}'::jsonb) || jsonb_build_object(
      'nome', case email when 'rosileia@example.com' then 'Rosileia' else 'Adriele' end)
where email in ('rosileia@example.com', 'adriele@example.com');

-- Conferência: deve listar as duas com role = admin
select email, raw_app_meta_data ->> 'role' as papel, raw_user_meta_data ->> 'nome' as nome
from auth.users
where email in ('rosileia@example.com', 'adriele@example.com');
