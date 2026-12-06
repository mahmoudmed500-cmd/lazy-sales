-- Voice Sales - Supabase schema
-- Run this once in the Supabase SQL Editor (Dashboard -> SQL Editor -> New query).

create extension if not exists "pgcrypto";

create table if not exists public.sales (
    id uuid primary key default gen_random_uuid(),
    item_name text not null,
    quantity integer not null default 1 check (quantity > 0),
    price numeric(12, 2) not null default 0 check (price >= 0),
    logged_by text not null,
    raw_transcript text,
    created_at timestamptz not null default now()
);

create index if not exists sales_created_at_idx
    on public.sales (created_at desc);

-- Realtime needs the full old row for UPDATE/DELETE events.
alter table public.sales replica identity full;

-- Row Level Security ---------------------------------------------------------
-- The mobile app uses the public anon key for SELECT + Realtime, and for the
-- edit/delete actions described in the app. INSERT is deliberately NOT allowed
-- for anon: only the FastAPI backend (service_role key) can create sales.
alter table public.sales enable row level security;

drop policy if exists "shop_can_read_sales" on public.sales;
create policy "shop_can_read_sales"
    on public.sales
    for select
    to anon, authenticated
    using (true);

drop policy if exists "shop_can_update_sales" on public.sales;
create policy "shop_can_update_sales"
    on public.sales
    for update
    to anon, authenticated
    using (true)
    with check (true);

drop policy if exists "shop_can_delete_sales" on public.sales;
create policy "shop_can_delete_sales"
    on public.sales
    for delete
    to anon, authenticated
    using (true);

revoke insert on public.sales from anon, authenticated;
grant select, update, delete on public.sales to anon, authenticated;
grant all on public.sales to service_role;

-- Realtime -------------------------------------------------------------------
do $$
begin
    if not exists (
        select 1
        from pg_publication_tables
        where pubname = 'supabase_realtime'
          and schemaname = 'public'
          and tablename = 'sales'
    ) then
        alter publication supabase_realtime add table public.sales;
    end if;
end;
$$;
