# controle_docente

Escala do corpo docente: professores, turmas, ausências/substituições, quadro do dia e produtividade por carga horária.

O sistema é um único arquivo, `index.html`. Ele guarda os dados de um destes dois jeitos:

| Modo | Quando | Onde ficam os dados |
|---|---|---|
| Navegador | `SUPABASE_URL` e `SUPABASE_ANON_KEY` vazios (padrão) | `localStorage` de cada navegador; ninguém mais vê |
| Supabase | as duas constantes preenchidas | banco Postgres no Supabase, compartilhado e em tempo real |

## Conectar ao Supabase

1. **Crie o projeto** em <https://supabase.com> (New project).
2. **Crie as tabelas:** no projeto, abra **SQL Editor → New query**, cole todo o conteúdo de [`supabase/schema.sql`](supabase/schema.sql) e clique em **Run**.
   O script pode ser rodado de novo sem perder dados.
3. **Pegue as credenciais** em **Project Settings → API**:
   - *Project URL*
   - chave **anon** / **publishable** (nunca a `service_role`)
4. **Preencha no `index.html`** (bloco "CONFIGURAÇÃO DO SUPABASE"):
   ```js
   const SUPABASE_URL = 'https://SEU-PROJETO.supabase.co';
   const SUPABASE_ANON_KEY = 'sua-chave-anon';
   ```
5. **Abra o sistema.** O topo deve mostrar "🟢 Conectado ao Supabase — sincronizado em tempo real".
6. **Dados que já estavam no navegador:** aparece o botão **"Importar dados salvos neste navegador para o Supabase"**. Clique **uma vez** em cada navegador que tiver dados; eles são copiados para o banco e a cópia local vira backup.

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

Quem abre o link só **consulta** a escala (calendário, status do dia, quadro do dia, pendências).
Cadastrar, editar, remover e ver a **Produtividade** exige entrar como administradora (botão **🔐 Entrar**).

| Administradora | E-mail |
|---|---|
| Rosileia | `rosileia@example.com` |
| Adriele | `adriele@example.com` |

As senhas **não ficam no repositório**, que é público. Elas são definidas no Supabase.

- **Modo Supabase:** rode [`supabase/usuarios_admin.sql`](supabase/usuarios_admin.sql) no SQL Editor, depois do `schema.sql`, para criar as duas contas.
  Antes de rodar, troque `TROQUE-ESTA-SENHA` no script pela senha inicial, e não faça commit do arquivo com a senha real.
  O banco só aceita gravação de contas com `app_metadata.role = 'admin'`, então a proteção vale mesmo para quem tentar gravar fora da tela.
  Troque a senha em **Authentication → Users**. Desative cadastros públicos em **Authentication → Sign In / Providers → Allow new users to sign up**.
- **Modo navegador:** as contas estão em `ADMINS_LOCAIS` no `index.html`, com a senha guardada como hash SHA-256.
  O hash vem vazio, o que desativa o login nesse modo. Para ativar, gere um com `await sha256('senha')` no console do navegador e use uma senha diferente da do Supabase.
  A conferência é feita na própria página, então isso só separa as telas e **não protege os dados**. Para proteção de verdade, use o Supabase.
- A leitura dos dados continua pública, então a Produtividade fica escondida na tela, mas os números que ela usa podem ser lidos pela API por quem tiver o link.

## Tabelas

- **professores**: nome, disciplina, tipo (`Efetivo`, `Substituto`, `Horista`), carga (`25` ou `40`; ignorada para Horista)
- **turmas**: nome, turno (`Manhã`, `Tarde`, `Noite`), sala, professor (fica nulo se o professor for excluído), dias da semana (`0` = domingo … `6` = sábado), data de início e de fim
- **ausencias**: professor (apagada junto se o professor for excluído), período, turno (`Manhã`, `Tarde`, `Noite`, `Dia todo`), tipo, substituto (fica nulo se o substituto for excluído)
