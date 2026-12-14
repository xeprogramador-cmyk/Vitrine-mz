-- Respostas aos comentários. Supabase: SQL Editor > colar > Run (uma vez em cada projeto).
create table if not exists replies(id uuid primary key default gen_random_uuid(), review_id uuid not null references reviews(id) on delete cascade, store_id uuid not null, user_id uuid not null default auth.uid(), autor text, loja boolean not null default false, texto text not null check(char_length(texto) between 1 and 500), created_at timestamptz default now());
alter table replies enable row level security;
create policy "ver respostas" on replies for select to authenticated using(true);
create policy "responder" on replies for insert to authenticated with check(user_id=auth.uid() and exists(select 1 from reviews r where r.id=review_id and r.store_id=replies.store_id) and (not loja or exists(select 1 from stores s where s.id=replies.store_id and s.owner=auth.uid())));
alter publication supabase_realtime add table replies;
