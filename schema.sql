-- VITRINE MZ - schema SUPABASE. Rode ESTE MESMO arquivo em CADA projeto Supabase que usar
-- (posicoes 1 a 6). SQL Editor > New query > colar tudo > Run. Use projetos NOVOS.
create extension if not exists pgcrypto;

create table profiles(id uuid primary key references auth.users on delete cascade, nome text, telefone text, tipo text default 'cliente', created_at timestamptz default now());
create function handle_new_user() returns trigger language plpgsql security definer set search_path=public as $$
begin insert into profiles(id,nome,telefone,tipo) values(new.id,new.raw_user_meta_data->>'nome',new.raw_user_meta_data->>'telefone',coalesce(new.raw_user_meta_data->>'tipo','cliente')) on conflict do nothing; return new; end $$;
create trigger on_auth_user_created after insert on auth.users for each row execute function handle_new_user();

create table stores(id uuid primary key default gen_random_uuid(), owner uuid not null unique default auth.uid(), owner_email text not null default lower(auth.jwt()->>'email'), nome text not null, categoria text not null, descricao text, endereco text not null, cidade text not null, lat double precision, lng double precision, whatsapp text, foto_url text, docs jsonb not null default '[]', status text not null default 'em_analise', created_at timestamptz default now());
create table products(id uuid primary key default gen_random_uuid(), store_id uuid not null, owner uuid not null default auth.uid(), owner_email text not null default lower(auth.jwt()->>'email'), nome text not null, preco numeric not null check(preco>=0), stock int not null default 0, tamanhos text[] default '{}', foto_url text, created_at timestamptz default now());
create table favorites(user_id uuid not null default auth.uid(), user_email text not null default lower(auth.jwt()->>'email'), product_id uuid not null, primary key(user_id,product_id));
create table follows(user_id uuid not null default auth.uid(), user_email text not null default lower(auth.jwt()->>'email'), store_id uuid not null, primary key(user_id,store_id));
create table reviews(id uuid primary key default gen_random_uuid(), store_id uuid not null, user_id uuid not null default auth.uid(), nota int check(nota between 1 and 5), texto text, autor text, created_at timestamptz default now());
create table orders(id uuid primary key default gen_random_uuid(), user_id uuid not null default auth.uid(), cliente_email text default lower(auth.jwt()->>'email'), store_id uuid not null, cliente_nome text, cliente_tel text, total numeric not null, status text not null default 'pendente' check(status in('pendente','confirmado','recusado')), created_at timestamptz default now());
create table order_items(id uuid primary key default gen_random_uuid(), order_id uuid not null references orders on delete cascade, product_id uuid, nome text, preco numeric, qty int, size text);
create table notifs(id uuid primary key default gen_random_uuid(), to_email text not null, texto text, lido boolean default false, from_uid uuid default auth.uid(), created_at timestamptz default now());

-- loja entra em vigor (ativa) quando tem comprovativos + 1 produto publicado
create function activate_store() returns trigger language plpgsql security definer set search_path=public as $$
begin update stores set status='ativa' where id=new.store_id and owner=new.owner and status='em_analise' and jsonb_array_length(docs)>0; return new; end $$;
create trigger trg_activate after insert on products for each row execute function activate_store();

-- o dono nao pode se auto-ativar: sem permissao na coluna "status"
revoke insert,update on stores from authenticated;
grant insert(id,nome,categoria,descricao,endereco,cidade,lat,lng,whatsapp,foto_url,docs) on stores to authenticated;
grant update(nome,categoria,descricao,endereco,cidade,lat,lng,whatsapp,foto_url,docs) on stores to authenticated;
revoke insert,update on orders from authenticated;
grant insert(id,store_id,cliente_nome,cliente_tel,total) on orders to authenticated;
grant update(status) on orders to authenticated;
revoke update on notifs from authenticated; grant update(lido) on notifs to authenticated;

alter table profiles enable row level security; alter table stores enable row level security; alter table products enable row level security; alter table favorites enable row level security; alter table follows enable row level security; alter table reviews enable row level security; alter table orders enable row level security; alter table order_items enable row level security; alter table notifs enable row level security;

create policy "perfil proprio" on profiles for all to authenticated using(id=auth.uid()) with check(id=auth.uid());
create policy "ver lojas" on stores for select to authenticated using(status='ativa' or owner=auth.uid());
create policy "criar loja" on stores for insert to authenticated with check(owner=auth.uid());
create policy "editar loja" on stores for update to authenticated using(owner=auth.uid());
create policy "ver produtos" on products for select to authenticated using(true);
create policy "publicar produtos" on products for insert to authenticated with check(owner=auth.uid() and owner_email=lower(auth.jwt()->>'email'));
create policy "editar produtos" on products for update to authenticated using(owner=auth.uid());
create policy "apagar produtos" on products for delete to authenticated using(owner=auth.uid());
create policy "ver favoritos" on favorites for select to authenticated using(true);
create policy "dar favorito" on favorites for insert to authenticated with check(user_id=auth.uid());
create policy "tirar favorito" on favorites for delete to authenticated using(user_id=auth.uid());
create policy "ver seguidores" on follows for select to authenticated using(true);
create policy "seguir" on follows for insert to authenticated with check(user_id=auth.uid());
create policy "deixar de seguir" on follows for delete to authenticated using(user_id=auth.uid());
create policy "ver avaliacoes" on reviews for select to authenticated using(true);
create policy "avaliar" on reviews for insert to authenticated with check(user_id=auth.uid());
create policy "ver pedidos" on orders for select to authenticated using(user_id=auth.uid() or exists(select 1 from stores s where s.id=store_id and s.owner=auth.uid()));
create policy "fazer pedido" on orders for insert to authenticated with check(user_id=auth.uid());
create policy "loja atualiza pedido" on orders for update to authenticated using(exists(select 1 from stores s where s.id=store_id and s.owner=auth.uid()));
create policy "ver itens" on order_items for select to authenticated using(exists(select 1 from orders o where o.id=order_id and (o.user_id=auth.uid() or exists(select 1 from stores s where s.id=o.store_id and s.owner=auth.uid()))));
create policy "criar itens" on order_items for insert to authenticated with check(exists(select 1 from orders o where o.id=order_id and o.user_id=auth.uid()));
create policy "ver meus avisos" on notifs for select to authenticated using(to_email=lower(auth.jwt()->>'email'));
create policy "enviar aviso" on notifs for insert to authenticated with check(from_uid=auth.uid());
create policy "ler aviso" on notifs for update to authenticated using(to_email=lower(auth.jwt()->>'email'));

-- fotos (publicas) e comprovativos (privados)
insert into storage.buckets(id,name,public) values('lojas','lojas',true),('docs','docs',false) on conflict do nothing;
create policy "fotos ver" on storage.objects for select using(bucket_id='lojas');
create policy "fotos enviar" on storage.objects for insert to authenticated with check(bucket_id='lojas' and (storage.foldername(name))[1]=auth.uid()::text);
create policy "docs enviar" on storage.objects for insert to authenticated with check(bucket_id='docs' and (storage.foldername(name))[1]=auth.uid()::text);
create policy "docs ver dono" on storage.objects for select to authenticated using(bucket_id='docs' and (storage.foldername(name))[1]=auth.uid()::text);

-- tempo real
alter publication supabase_realtime add table stores, products, orders, reviews, favorites, follows, notifs;

-- Respostas aos comentários. Supabase: SQL Editor > colar > Run (uma vez em cada projeto).
create table if not exists replies(id uuid primary key default gen_random_uuid(), review_id uuid not null references reviews(id) on delete cascade, store_id uuid not null, user_id uuid not null default auth.uid(), autor text, loja boolean not null default false, texto text not null check(char_length(texto) between 1 and 500), created_at timestamptz default now());
alter table replies enable row level security;
create policy "ver respostas" on replies for select to authenticated using(true);
create policy "responder" on replies for insert to authenticated with check(user_id=auth.uid() and exists(select 1 from reviews r where r.id=review_id and r.store_id=replies.store_id) and (not loja or exists(select 1 from stores s where s.id=replies.store_id and s.owner=auth.uid())));
alter publication supabase_realtime add table replies;

-- Stories de 12 ou 24 horas. Supabase: SQL Editor > colar > Run (uma vez em cada projeto).
create table if not exists stories(id uuid primary key default gen_random_uuid(), store_id uuid not null, owner uuid not null default auth.uid(), texto text, foto_url text not null, expires_at timestamptz not null, created_at timestamptz default now());
alter table stories enable row level security;
create policy "ver stories" on stories for select to authenticated using(expires_at>now() or owner=auth.uid());
create policy "publicar stories" on stories for insert to authenticated with check(owner=auth.uid() and expires_at<=now()+interval '25 hours' and exists(select 1 from stores s where s.id=stories.store_id and s.owner=auth.uid()));
create policy "apagar stories" on stories for delete to authenticated using(owner=auth.uid());
alter publication supabase_realtime add table stories;
