-- PRINCE HOME SERVICES: reviews and commission.
-- Only ADDS new tables and functions. Existing data is not changed or deleted.
-- Safe to run more than once.
begin;

create table if not exists public.commission (
  id int primary key default 1 check (id = 1),
  percent int not null default 20 check (percent between 0 and 90)
);
insert into public.commission (id) values (1) on conflict do nothing;

create table if not exists public.payouts (
  booking_id bigint primary key references public.bookings(id) on delete cascade,
  worker_id uuid not null references public.profiles(id) on delete cascade,
  method text not null,
  total int not null,
  percent int not null,
  company_share int not null,
  settled boolean not null default false,
  created_at timestamptz not null default now()
);

create table if not exists public.reviews (
  booking_id bigint primary key references public.bookings(id) on delete cascade,
  worker_id uuid references public.profiles(id) on delete cascade,
  worker_stars int not null check (worker_stars between 1 and 5),
  app_stars int not null check (app_stars between 1 and 5),
  comment text not null default '',
  created_at timestamptz not null default now()
);

alter table public.commission enable row level security;
alter table public.payouts enable row level security;
alter table public.reviews enable row level security;

-- when a booking becomes paid, note the company's share at today's percent
create or replace function public._add_payout() returns trigger
language plpgsql security definer set search_path = public as $$
declare p int;
begin
  if new.payment_status = 'paid' and old.payment_status <> 'paid' and new.worker_id is not null then
    select percent into p from commission where id = 1;
    insert into payouts (booking_id, worker_id, method, total, percent, company_share)
    values (new.id, new.worker_id, new.payment_method, new.price, p, round(new.price * p / 100.0))
    on conflict (booking_id) do nothing;
  end if;
  return new;
end $$;

drop trigger if exists on_booking_paid on public.bookings;
create trigger on_booking_paid after update of payment_status on public.bookings
  for each row execute function public._add_payout();

-- bookings that were already paid before today
insert into public.payouts (booking_id, worker_id, method, total, percent, company_share)
select b.id, b.worker_id, b.payment_method, b.price, c.percent, round(b.price * c.percent / 100.0)
from public.bookings b, public.commission c
where b.payment_status = 'paid' and b.worker_id is not null
on conflict (booking_id) do nothing;

-- customer: paid bookings, with the worker's name and rating
create or replace function public.my_rewards() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform _need('customer');
  return (select coalesce(jsonb_agg(jsonb_build_object(
      'id', b.id, 'service_id', b.service_id, 'price', b.price, 'worker_name', w.full_name,
      'rating', (select round(avg(worker_stars), 1) from reviews r where r.worker_id = b.worker_id),
      'jobs', (select count(*) from bookings x where x.worker_id = b.worker_id and x.status = 'completed'),
      'my_stars', (select worker_stars from reviews r where r.booking_id = b.id)
    ) order by b.id desc), '[]'::jsonb)
    from bookings b join profiles w on w.id = b.worker_id
    where b.customer_id = auth.uid() and b.status = 'completed' and b.payment_status = 'paid');
end $$;

create or replace function public.submit_review(p_id bigint, p_worker int, p_app int, p_comment text) returns void
language plpgsql security definer set search_path = public as $$
declare w uuid;
begin
  perform _need('customer');
  select worker_id into w from bookings
  where id = p_id and customer_id = auth.uid() and status = 'completed' and payment_status = 'paid';
  if w is null then raise exception 'err_changed'; end if;
  insert into reviews (booking_id, worker_id, worker_stars, app_stars, comment)
  values (p_id, w, p_worker, p_app, left(coalesce(p_comment, ''), 300))
  on conflict (booking_id) do nothing;
end $$;

-- worker: own earnings and rating
create or replace function public.my_earnings() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform _need('worker');
  return (select jsonb_build_object(
      'share', coalesce(sum(total - company_share), 0),
      'to_give', coalesce(sum(company_share) filter (where method = 'cash' and not settled), 0),
      'to_get', coalesce(sum(total - company_share) filter (where method = 'upi' and not settled), 0),
      'rating', (select round(avg(worker_stars), 1) from reviews where worker_id = auth.uid()),
      'reviews', (select count(*) from reviews where worker_id = auth.uid()))
    from payouts where worker_id = auth.uid());
end $$;

-- admin: company commission and what is still to be settled
create or replace function public.admin_money() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform _need('admin');
  return jsonb_build_object(
    'percent', (select percent from commission where id = 1),
    'commission', (select coalesce(sum(company_share), 0) from payouts),
    'app_rating', (select round(avg(app_stars), 1) from reviews),
    'open', (select coalesce(jsonb_agg(jsonb_build_object(
        'id', p.booking_id, 'worker', w.full_name, 'method', p.method,
        'amount', case when p.method = 'cash' then p.company_share else p.total - p.company_share end
      ) order by p.booking_id desc), '[]'::jsonb)
      from payouts p join profiles w on w.id = p.worker_id where not p.settled));
end $$;

create or replace function public.admin_set_commission(p_percent int) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform _need('admin');
  update commission set percent = p_percent where id = 1;
end $$;

create or replace function public.admin_settle(p_id bigint) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform _need('admin');
  update payouts set settled = true where booking_id = p_id;
end $$;

revoke execute on function public._add_payout(), public.my_rewards(), public.submit_review(bigint,int,int,text),
  public.my_earnings(), public.admin_money(), public.admin_set_commission(int), public.admin_settle(bigint)
  from public, anon;
grant execute on function public.my_rewards(), public.submit_review(bigint,int,int,text),
  public.my_earnings(), public.admin_money(), public.admin_set_commission(int), public.admin_settle(bigint)
  to authenticated;

commit;

select 'reviews and commission are ready' as result;
