-- Agenda Cultural RP — configuração do banco (Supabase)
-- Como usar: no Supabase, abra "SQL Editor" > "New query", cole TODO este arquivo,
-- troque o e-mail na última seção pelo seu e clique em "Run".

-- 1) Quem é organização (pode aprovar sugestões, anexar flyers e ocultar eventos)
create table if not exists public.admins (
  email text primary key
);
alter table public.admins enable row level security;

create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.admins
    where lower(email) = lower(coalesce(auth.jwt() ->> 'email', ''))
  );
$$;
grant execute on function public.is_admin() to anon, authenticated;

-- 2) Sugestões enviadas pelo formulário (qualquer pessoa envia; só a organização lê)
create table if not exists public.sugestoes (
  id bigint generated always as identity primary key,
  dados jsonb not null check (pg_column_size(dados) < 20000),
  criado_em timestamptz not null default now()
);
alter table public.sugestoes enable row level security;
drop policy if exists "qualquer um envia sugestao" on public.sugestoes;
create policy "qualquer um envia sugestao" on public.sugestoes
  for insert to anon, authenticated with check (true);
drop policy if exists "organizacao le sugestoes" on public.sugestoes;
create policy "organizacao le sugestoes" on public.sugestoes
  for select to authenticated using (public.is_admin());
drop policy if exists "organizacao apaga sugestoes" on public.sugestoes;
create policy "organizacao apaga sugestoes" on public.sugestoes
  for delete to authenticated using (public.is_admin());

-- 3) Eventos aprovados a partir das sugestões (todo mundo vê)
create table if not exists public.eventos_extra (
  id bigint generated always as identity primary key,
  dados jsonb not null,
  criado_em timestamptz not null default now()
);
alter table public.eventos_extra enable row level security;
drop policy if exists "todos veem eventos extra" on public.eventos_extra;
create policy "todos veem eventos extra" on public.eventos_extra
  for select to anon, authenticated using (true);
drop policy if exists "organizacao edita eventos extra" on public.eventos_extra;
create policy "organizacao edita eventos extra" on public.eventos_extra
  for all to authenticated using (public.is_admin()) with check (public.is_admin());

-- 4) Flyers anexados pela organização aos eventos (todo mundo vê)
create table if not exists public.flyers (
  item_id text primary key,
  url text not null,
  path text
);
alter table public.flyers enable row level security;
drop policy if exists "todos veem flyers" on public.flyers;
create policy "todos veem flyers" on public.flyers
  for select to anon, authenticated using (true);
drop policy if exists "organizacao edita flyers" on public.flyers;
create policy "organizacao edita flyers" on public.flyers
  for all to authenticated using (public.is_admin()) with check (public.is_admin());

-- 5) Eventos que a organização escondeu do site
create table if not exists public.ocultos (
  item_id text primary key
);
alter table public.ocultos enable row level security;
drop policy if exists "todos veem ocultos" on public.ocultos;
create policy "todos veem ocultos" on public.ocultos
  for select to anon, authenticated using (true);
drop policy if exists "organizacao edita ocultos" on public.ocultos;
create policy "organizacao edita ocultos" on public.ocultos
  for all to authenticated using (public.is_admin()) with check (public.is_admin());

-- 6) Pasta pública de imagens "flyers" (até 8 MB, só imagens)
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('flyers', 'flyers', true, 8388608, array['image/jpeg','image/png','image/webp','image/gif'])
on conflict (id) do update set public = true, file_size_limit = 8388608,
  allowed_mime_types = array['image/jpeg','image/png','image/webp','image/gif'];

drop policy if exists "todos veem flyers (arquivos)" on storage.objects;
create policy "todos veem flyers (arquivos)" on storage.objects
  for select to anon, authenticated using (bucket_id = 'flyers');
drop policy if exists "qualquer um envia flyer de sugestao" on storage.objects;
create policy "qualquer um envia flyer de sugestao" on storage.objects
  for insert to anon, authenticated
  with check (bucket_id = 'flyers' and (storage.foldername(name))[1] = 'sugestoes');
drop policy if exists "organizacao gerencia flyers (arquivos)" on storage.objects;
create policy "organizacao gerencia flyers (arquivos)" on storage.objects
  for all to authenticated
  using (bucket_id = 'flyers' and public.is_admin())
  with check (bucket_id = 'flyers' and public.is_admin());

-- 7) Libera as tabelas para o site (as regras acima continuam valendo)
grant usage on schema public to anon, authenticated;
grant insert on public.sugestoes to anon, authenticated;
grant select, delete on public.sugestoes to authenticated;
grant select on public.eventos_extra, public.flyers, public.ocultos to anon, authenticated;
grant insert, update, delete on public.eventos_extra, public.flyers, public.ocultos to authenticated;

-- 8) TROQUE pelo SEU e-mail (o mesmo que você vai usar para entrar no site)
insert into public.admins (email) values ('SEU_EMAIL_AQUI@exemplo.com')
on conflict do nothing;
