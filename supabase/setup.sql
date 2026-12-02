-- Espectro · perfiles y respuestas
-- Pegar completo en Supabase → SQL Editor → Run.
-- ANTES: reemplaza TU_CORREO@ejemplo.com por el correo de tu usuario administrador.

create table if not exists public.esp_profiles(
  pid uuid primary key,
  secret text not null,
  username text not null,
  tipo text not null check (tipo in ('becado','infectologo','est_qf','qf','micro')),
  created_at timestamptz not null default now(),
  last_seen timestamptz not null default now(),
  xp int default 0, correct int default 0, answered int default 0, streak int default 0,
  best_combo int default 0, cases_done int default 0, badges int default 0, topics_done int default 0,
  topic_best jsonb default '{}'::jsonb
);
create unique index if not exists esp_profiles_username on public.esp_profiles (lower(username));

create table if not exists public.esp_answers(
  id bigserial primary key,
  pid uuid not null references public.esp_profiles(pid) on delete cascade,
  mode text, qid text, tema text, pregunta text, ok boolean,
  at timestamptz not null default now()
);
create index if not exists esp_answers_pid_at on public.esp_answers(pid, at desc);

alter table public.esp_profiles enable row level security;
alter table public.esp_answers  enable row level security;

-- Quién es administrador (solo estos correos pueden leer los datos)
create or replace function public.esp_is_admin() returns boolean
language sql stable as $$
  select coalesce(auth.jwt()->>'email','') = any (array['TU_CORREO@ejemplo.com'])
$$;

drop policy if exists esp_admin_read on public.esp_profiles;
create policy esp_admin_read on public.esp_profiles for select to authenticated using (public.esp_is_admin());
drop policy if exists esp_admin_del on public.esp_profiles;
create policy esp_admin_del on public.esp_profiles for delete to authenticated using (public.esp_is_admin());
drop policy if exists esp_admin_read_a on public.esp_answers;
create policy esp_admin_read_a on public.esp_answers for select to authenticated using (public.esp_is_admin());

-- Única puerta de entrada para la app: crea/actualiza el perfil y guarda respuestas.
create or replace function public.esp_sync(p_pid uuid, p_secret text, p_username text, p_tipo text, p_stats jsonb, p_answers jsonb)
returns text language plpgsql security definer set search_path = public as $$
declare s text;
begin
  if p_username is null or length(trim(p_username)) not between 2 and 30 then return 'bad'; end if;
  if p_tipo not in ('becado','infectologo','est_qf','qf','micro') then return 'bad'; end if;
  if p_secret is null or length(p_secret) < 32 then return 'bad'; end if;
  if exists (select 1 from esp_profiles where lower(username) = lower(trim(p_username)) and pid <> p_pid) then return 'taken'; end if;

  select secret into s from esp_profiles where pid = p_pid;
  if not found then
    insert into esp_profiles(pid, secret, username, tipo) values (p_pid, p_secret, trim(p_username), p_tipo);
  elsif s <> p_secret then
    return 'forbidden';
  end if;

  update esp_profiles set
    username = trim(p_username), tipo = p_tipo, last_seen = now(),
    xp = coalesce((p_stats->>'xp')::int, xp),
    correct = coalesce((p_stats->>'correct')::int, correct),
    answered = coalesce((p_stats->>'answered')::int, answered),
    streak = coalesce((p_stats->>'streak')::int, streak),
    best_combo = coalesce((p_stats->>'best_combo')::int, best_combo),
    cases_done = coalesce((p_stats->>'cases_done')::int, cases_done),
    badges = coalesce((p_stats->>'badges')::int, badges),
    topics_done = coalesce((p_stats->>'topics_done')::int, topics_done),
    topic_best = coalesce(p_stats->'topic_best', topic_best)
  where pid = p_pid;

  insert into esp_answers(pid, mode, qid, tema, pregunta, ok, at)
  select p_pid, left(x->>'m',20), left(x->>'id',40), left(x->>'t',80), left(x->>'q',300), (x->>'ok')::boolean,
         least(coalesce((x->>'at')::timestamptz, now()), now())
  from (select x from jsonb_array_elements(coalesce(p_answers,'[]'::jsonb)) x limit 200) t;

  return 'ok';
end $$;

revoke all on function public.esp_sync(uuid,text,text,text,jsonb,jsonb) from public;
grant execute on function public.esp_sync(uuid,text,text,text,jsonb,jsonb) to anon, authenticated;
