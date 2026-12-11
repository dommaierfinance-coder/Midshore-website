-- Money tab: expenses, mileage and receipt photos.
-- New tables copy the structure and owner-only access rules of the existing jobs table.
create table if not exists public.expenses (like public.jobs including all);
create table if not exists public.mileage (like public.jobs including all);
alter table public.expenses enable row level security;
alter table public.mileage enable row level security;
grant select, insert, update, delete on public.expenses, public.mileage to authenticated;

do $$
declare p record; t text;
begin
  foreach t in array array['expenses','mileage'] loop
    for p in select * from pg_policies where schemaname = 'public' and tablename = 'jobs' loop
      if not exists (select 1 from pg_policies where schemaname = 'public' and tablename = t and policyname = p.policyname) then
        execute format('create policy %I on public.%I as %s for %s to %s %s %s',
          p.policyname, t, p.permissive, p.cmd, array_to_string(p.roles, ','),
          case when p.qual is not null then 'using (' || p.qual || ')' else '' end,
          case when p.with_check is not null then 'with check (' || p.with_check || ')' else '' end);
      end if;
    end loop;
  end loop;
end $$;

-- Private bucket for receipt photos, readable and writable only by the Job Desk owner.
insert into storage.buckets (id, name, public) values ('receipts', 'receipts', false)
on conflict (id) do nothing;

do $$
declare q text;
begin
  select coalesce(qual, with_check) into q from pg_policies
   where schemaname = 'public' and tablename = 'jobs' and coalesce(qual, with_check) is not null limit 1;
  if q is null then raise exception 'No owner rule found on jobs'; end if;
  if not exists (select 1 from pg_policies where schemaname = 'storage' and tablename = 'objects' and policyname = 'receipts_owner') then
    execute format('create policy receipts_owner on storage.objects for all to authenticated using (bucket_id = %L and (%s)) with check (bucket_id = %L and (%s))', 'receipts', q, 'receipts', q);
  end if;
end $$;

select 'Money tab ready' as result;
