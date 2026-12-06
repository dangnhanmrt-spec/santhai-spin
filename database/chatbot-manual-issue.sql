CREATE OR REPLACE FUNCTION security_private.chatbot_admin(p_action text, p_data jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare role_name text:=security_private.chatbot_role(); result jsonb; actor_email text; p public.chatbot_voucher_pools; r public.chatbot_rounds; target public.chatbot_rounds; n integer; total integer; sid uuid; login_time timestamptz; main_id uuid; prize text; camp text; codes text[];
begin
 if role_name is null then raise exception 'Tài khoản chưa được cấp quyền' using errcode='42501'; end if;
 select email into actor_email from auth.users where id=auth.uid();
 if p_action='context' then
  sid:=nullif(auth.jwt()->>'session_id','')::uuid;
  select created_at into login_time from auth.sessions where id=sid and user_id=auth.uid();
  if login_time is not null then
   insert into security_private.chatbot_sessions(session_id,user_id,login_at) values(sid,auth.uid(),login_time) on conflict do nothing;
   if found then insert into security_private.chatbot_audit(actor,email,action,details) values(auth.uid(),actor_email,'session',jsonb_build_object('login_at',login_time)); end if;
  end if;
  return jsonb_build_object('role',role_name);
 end if;
 if p_action='rounds' then return coalesce((select jsonb_agg(to_jsonb(x) order by x.created_at desc) from public.chatbot_rounds x),'[]'); end if;
 if p_action in ('members','grant','revoke','logs','create','prepare','close','transfer','activate') and role_name<>'owner' then raise exception 'Chỉ chủ sở hữu được thực hiện' using errcode='42501'; end if;
 if p_action in ('import','export') and role_name not in ('owner','manager') then raise exception 'Cần quyền quản lý kho' using errcode='42501'; end if;
 if p_action='members' then return coalesce((select jsonb_agg(to_jsonb(m) order by email) from security_private.chatbot_members m),'[]');
 elsif p_action='logs' then return coalesce((select jsonb_agg(to_jsonb(x) order by id desc) from (select * from security_private.chatbot_audit order by id desc limit 100 offset greatest(0,least(coalesce((p_data->>'offset')::integer,0),1000000))) x),'[]');
 elsif p_action in ('grant','revoke') then
  if lower(btrim(p_data->>'email'))='dangnhan.mrt@gmail.com' then raise exception 'Không thay đổi chủ sở hữu'; end if;
  if coalesce(p_data->>'email','') !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$' then raise exception 'Email không hợp lệ'; end if;
  if p_action='grant' then insert into security_private.chatbot_members(email,role) values(lower(btrim(p_data->>'email')),p_data->>'role') on conflict(email) do update set role=excluded.role;
  else delete from security_private.chatbot_members where email=lower(btrim(p_data->>'email')); end if;
  result:=jsonb_build_object('email',lower(btrim(p_data->>'email')),'role',p_data->>'role');
 elsif p_action='import' then
  select * into p from public.chatbot_voucher_pools where id=(p_data->>'pool_id')::uuid for share;
  select * into r from public.chatbot_rounds where id=p.round_id;
  if p.id is null or r.status='closed' then raise exception 'Kho đã chốt hoặc không tồn tại'; end if;
  select array_agg(upper(btrim(value))) into codes from jsonb_array_elements_text(p_data->'codes');
  total:=coalesce(array_length(codes,1),0);
  if total<1 or total>10000 or exists(select 1 from unnest(codes) c where c !~ '^[A-Z0-9_-]{5,64}$') then raise exception 'Nhập 1–10.000 mã hợp lệ, mỗi mã 5–64 ký tự'; end if;
  insert into public.chatbot_vouchers(pool_id,code) select p.id,c from unnest(codes) c on conflict(code) do nothing;
  get diagnostics n=row_count;
  result:=jsonb_build_object('pool_id',p.id,'pool',p.name,'inserted',n,'duplicates',total-n,'total',total);
 elsif p_action='export' then
  select * into p from public.chatbot_voucher_pools where id=(p_data->>'pool_id')::uuid;
  if p.id is null then raise exception 'Kho không tồn tại'; end if;
  select coalesce(jsonb_agg(to_jsonb(x)),'[]') into result from (select code,status from public.chatbot_vouchers where pool_id=p.id and (coalesce(p_data->>'filter','all')='all' or status=p_data->>'filter') order by created_at,id limit 1000 offset greatest(0,coalesce((p_data->>'offset')::integer,0))) x;
  insert into security_private.chatbot_audit(actor,email,action,details) values(auth.uid(),actor_email,'export',jsonb_build_object('pool',p.name,'count',jsonb_array_length(result),'filter',p_data->>'filter'));
  return result;

 elsif p_action='manual_issue' then
  if role_name not in ('owner','manager') then raise exception 'Cần quyền quản lý kho' using errcode='42501'; end if;
  if coalesce(jsonb_typeof(p_data->'ids'),'')<>'array' or jsonb_array_length(p_data->'ids') not between 1 and 10000 then raise exception 'Chọn từ 1 đến 10.000 mã'; end if;
  if nullif(p_data->>'request_id','') is null or length(p_data->>'request_id')>100 then raise exception 'Thiếu mã lần xử lý';end if;
  if length(coalesce(p_data->>'recipient',''))>200 then raise exception 'Thông tin người nhận tối đa 200 ký tự';end if;
  perform pg_advisory_xact_lock(hashtextextended('manual-issue:'||auth.uid()::text||':'||(p_data->>'request_id'),0));
  select details into result from security_private.chatbot_audit where action='manual_issue' and actor=auth.uid() and details->>'request_id'=p_data->>'request_id' limit 1;
  if found then
   if result->'ids' is distinct from p_data->'ids' or result->>'round_id' is distinct from p_data->>'round_id' then raise exception 'Lần xử lý không khớp';end if;
   return result;
  end if;
  select * into r from public.chatbot_rounds where id=(p_data->>'round_id')::uuid for share;
  if r.id is null or r.status='closed' then raise exception 'Đợt đã kết thúc; hãy chuyển mã tồn sang đợt mới'; end if;
  perform id from public.chatbot_voucher_pools where round_id=r.id order by (backup_for is not null),id for share;
  perform v.id from public.chatbot_vouchers v join public.chatbot_voucher_pools cp on cp.id=v.pool_id
   where cp.round_id=r.id and v.id in (select value::uuid from jsonb_array_elements_text(p_data->'ids')) order by v.id for update of v;
  select count(*) into n from public.chatbot_vouchers v join public.chatbot_voucher_pools cp on cp.id=v.pool_id
   where cp.round_id=r.id and v.status='available' and v.id in (select value::uuid from jsonb_array_elements_text(p_data->'ids'));
  if n<>jsonb_array_length(p_data->'ids') then raise exception 'Có mã đã được cấp, đã dọn hoặc không thuộc đợt này. Chưa thay đổi mã nào; hãy tải lại danh sách.';end if;
  update public.chatbot_vouchers set status='issued',issued_at=now(),
   customer_id='Thủ công'||case when nullif(btrim(p_data->>'recipient'),'') is null then '' else ' · '||btrim(p_data->>'recipient') end,
   event_id='manual:'||(p_data->>'request_id')||':'||id::text
   where id in (select value::uuid from jsonb_array_elements_text(p_data->'ids'));
  result:=jsonb_build_object('request_id',p_data->>'request_id','round_id',r.id,'round',r.name,'ids',p_data->'ids','count',n,'recipient',p_data->>'recipient',
   'codes',(select jsonb_agg(code order by code) from public.chatbot_vouchers where id in (select value::uuid from jsonb_array_elements_text(p_data->'ids'))));
 elsif p_action='prepare' then
  if nullif(p_data->>'entry_closes_at','') is null or (p_data->>'entry_closes_at')::timestamptz<=now() then raise exception 'Chọn giờ kết thúc trong tương lai';end if;
  result:=security_private.chatbot_admin('create',p_data);
  main_id:=(result->>'id')::uuid;
  perform security_private.chatbot_set_entry_deadline(main_id,(p_data->>'entry_closes_at')::timestamptz);
  if nullif(p_data->>'source_round','') is not null then
   perform security_private.chatbot_admin('transfer',jsonb_build_object('from',p_data->>'source_round','to',main_id));
  end if;
  return jsonb_build_object('id',main_id);
 elsif p_action='create' then
  camp:='ROUND_'||replace(gen_random_uuid()::text,'-','');
  insert into public.chatbot_rounds(name,campaign,is_test,status) values(btrim(p_data->>'name'),camp,false,'draft') returning * into r;
  foreach prize in array array['TP10k','x2TP','M2T1','Upsiz','15%'] loop
   insert into public.chatbot_voucher_pools(campaign,prize_code,name,is_test,enabled,round_id,expires_at) values(camp,prize,prize,r.is_test,false,r.id,null) returning id into main_id;
   insert into public.chatbot_voucher_pools(campaign,prize_code,name,is_test,enabled,round_id,backup_for,expires_at) values(camp||'_BACKUP',prize,prize||' — Backup',r.is_test,false,r.id,main_id,null);
  end loop;
  result:=to_jsonb(r);
 elsif p_action in ('close','activate') then
  select * into r from public.chatbot_rounds where id=(p_data->>'round_id')::uuid for update;
  if r.id is null then raise exception 'Đợt không tồn tại'; end if;
  -- Same lock order as issuance (main first, then backup); wait for in-flight allocations.
  perform id from public.chatbot_voucher_pools where round_id=r.id order by (backup_for is not null),id for update;
  if p_action='close' then
   if r.status<>'active' then raise exception 'Chỉ chốt đợt đang phát'; end if;
   if (p_data->>'settled') is distinct from 'true' then raise exception 'Cần xác nhận khách đã dùng hết lượt cũ trước khi chốt'; end if;
   update public.chatbot_voucher_pools set enabled=false where round_id=r.id;
   select jsonb_agg(to_jsonb(x)) into result from (select cp.prize_code,(cp.backup_for is not null) as backup,v.status,count(v.id) as quantity from public.chatbot_voucher_pools cp left join public.chatbot_vouchers v on v.pool_id=cp.id where cp.round_id=r.id group by cp.prize_code,cp.backup_for,v.status) x;
   update public.chatbot_rounds set status='closed',closed_at=now(),snapshot=result where id=r.id;
  else
   if r.status<>'draft' then raise exception 'Chỉ mở đợt chuẩn bị'; end if;
   if exists(select 1 from public.chatbot_rounds where is_test=r.is_test and status='active') then raise exception 'Cần chốt đợt cũ sau khi khách đã dùng hết lượt'; end if;
   if exists(select 1 from public.chatbot_voucher_pools where round_id=r.id and expires_at<=now()) then raise exception 'Đợt có kho hết hạn'; end if;
   if r.entry_closes_at is null or r.entry_closes_at<=now() then raise exception 'Chưa đặt giờ kết thúc hợp lệ';end if;
   if (select count(*) from public.chatbot_voucher_pools m where m.round_id=r.id and m.backup_for is null and exists(select 1 from public.chatbot_vouchers v where v.pool_id=m.id and v.status='available'))<3 then raise exception 'Cần ít nhất 3/5 giải có mã kho chính';end if;
   if (select count(*) from public.chatbot_voucher_pools m where m.round_id=r.id and m.backup_for is null)<>5 then raise exception 'Cần đủ 5 giải';end if;
   if exists(select 1 from public.chatbot_voucher_pools m where m.round_id=r.id and m.backup_for is null and not exists(select 1 from public.chatbot_vouchers v join public.chatbot_voucher_pools candidate on candidate.id=v.pool_id where (candidate.id=m.id or candidate.backup_for=m.id) and v.status='available' and (candidate.expires_at is null or candidate.expires_at>now()))) then raise exception 'Mỗi giải cần mã ở kho chính hoặc backup';end if;
   update public.chatbot_rounds set status='active' where id=r.id;
   update public.chatbot_voucher_pools set enabled=true where round_id=r.id;
  end if;
  result:=jsonb_build_object('round',r.name,'round_id',r.id);
 elsif p_action='transfer' then
  -- Lock rounds in stable order; issuance also locks pools before changing vouchers.
  perform id from public.chatbot_rounds where id in ((p_data->>'from')::uuid,(p_data->>'to')::uuid) order by id for update;
  select * into r from public.chatbot_rounds where id=(p_data->>'from')::uuid;
  select * into target from public.chatbot_rounds where id=(p_data->>'to')::uuid;
  if r.id is null or target.id is null or r.status<>'closed' or target.status not in ('draft','active') or r.is_test<>target.is_test then raise exception 'Chỉ chuyển từ đợt đã chốt sang đợt đang chuẩn bị hoặc đang vận hành'; end if;
  perform id from public.chatbot_voucher_pools where round_id in (r.id,target.id) order by (backup_for is not null),id for update;
  -- Round issuance deadlines do not expire unused voucher stock.
  -- Only unissued codes move; destination keeps its own schedule.
  update public.chatbot_vouchers v set pool_id=d.id
  from public.chatbot_voucher_pools s join public.chatbot_voucher_pools d
   on d.round_id=target.id and d.prize_code=s.prize_code
   and (d.backup_for is null)=(s.backup_for is null)
  where s.round_id=r.id and v.pool_id=s.id and v.status='available';
  get diagnostics n=row_count;
  result:=jsonb_build_object('from',r.name,'to',target.name,'moved',n);
 else raise exception 'Thao tác không hợp lệ'; end if;
 insert into security_private.chatbot_audit(actor,email,action,details) values(auth.uid(),actor_email,p_action,result);
 return result;
end $function$
;
