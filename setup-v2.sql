-- Run once in a NEW Supabase project (SQL Editor)
create table profiles(id uuid primary key references auth.users on delete cascade,name text,phone text,email text);
create table admins(id uuid primary key references auth.users on delete cascade);
create table promos(code text primary key,amount numeric not null);
insert into promos values('DRY10',10); -- sample code, change or delete
create table bookings(id bigint generated always as identity primary key,
 student uuid not null references profiles(id) on delete cascade, at timestamptz not null,
 classes int not null check(classes in(1,5,10)), price numeric not null check(price>=0), pickup text not null,
 status text not null default 'offered' check(status in('offered','pending','payment','confirmed')),
 by_admin boolean not null default false, method text, receipt text);
alter table profiles enable row level security;
alter table admins enable row level security;
alter table promos enable row level security;
alter table bookings enable row level security;
create function is_admin() returns boolean language sql security definer set search_path=public
 as $$select exists(select 1 from admins where id=auth.uid())$$;
create policy p on profiles for select using(id=auth.uid() or is_admin());
create policy a on admins for select using(id=auth.uid());
create policy br on bookings for select using(student=auth.uid() or is_admin());
create policy bi on bookings for insert with check(is_admin());
create policy bu on bookings for update using(is_admin());
-- prices are worked out here so students can't change them
create function request_booking(n int,at_time timestamptz,place text) returns void language sql security definer set search_path=public as $$
 insert into bookings(student,at,classes,pickup,price) values(auth.uid(),at_time,n,place,75*n-case n when 5 then 25 when 10 then 60 else 0 end)$$;
create function pay_booking(b bigint,m text,code text,path text) returns void language plpgsql security definer set search_path=public as $$
declare off numeric:=0;
begin
 if m is null or m not in('cash','card') then raise exception 'Choose cash or card'; end if;
 if m='card' and (path is null or path not like auth.uid()::text||'/receipt-%') then raise exception 'Upload your receipt'; end if;
 if m='card' and coalesce(code,'')<>'' then
  select amount into off from promos where promos.code=pay_booking.code;
  if not found then raise exception 'That promo code isn''t valid.'; end if;
 end if;
 update bookings set method=m,receipt=path,price=greatest(0,price-off),
  status=case when m='card' then 'payment' when by_admin then 'confirmed' else 'pending' end
  where id=b and student=auth.uid() and status='offered';
 if not found then raise exception 'Booking not available'; end if;
end$$;
create function new_user() returns trigger language plpgsql security definer set search_path=public as $$
begin insert into profiles values(new.id,new.raw_user_meta_data->>'name',new.raw_user_meta_data->>'phone',new.email);return new;end$$;
create trigger on_signup after insert on auth.users for each row execute function new_user();
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
 values('uploads','uploads',false,5242880,array['image/jpeg','image/png','image/webp','image/heic']);
create policy up_add on storage.objects for insert to authenticated
 with check(bucket_id='uploads' and (storage.foldername(name))[1]=auth.uid()::text);
create policy up_read on storage.objects for select to authenticated
 using(bucket_id='uploads' and ((storage.foldername(name))[1]=auth.uid()::text or is_admin()));
-- After registering, make yourself admin:
-- insert into admins select id from profiles where email='you@example.com';
