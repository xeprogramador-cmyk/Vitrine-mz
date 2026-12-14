-- Stories de 12 ou 24 horas. Supabase: SQL Editor > colar > Run (uma vez em cada projeto).
create table if not exists stories(id uuid primary key default gen_random_uuid(), store_id uuid not null, owner uuid not null default auth.uid(), texto text, foto_url text not null, expires_at timestamptz not null, created_at timestamptz default now());
alter table stories enable row level security;
create policy "ver stories" on stories for select to authenticated using(expires_at>now() or owner=auth.uid());
create policy "publicar stories" on stories for insert to authenticated with check(owner=auth.uid() and expires_at<=now()+interval '25 hours' and exists(select 1 from stores s where s.id=stories.store_id and s.owner=auth.uid()));
create policy "apagar stories" on stories for delete to authenticated using(owner=auth.uid());
alter publication supabase_realtime add table stories;
