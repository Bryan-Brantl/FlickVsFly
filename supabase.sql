-- FlickVsFly Etapa 9. Instalação ou migração dos pacotes anteriores. Uma única transação.
begin;
create schema if not exists flick;
revoke all on schema flick from public, anon, authenticated;
create table if not exists flick.players(
 id uuid primary key, name text not null check(length(trim(name)) between 1 and 48),
 elo int check(elo between 1 and 99999), steam text not null default '' check(length(steam)<=220),
 photo text not null default '' check(length(photo)<430000), archived boolean not null default false);
alter table flick.players add column if not exists peak int check(peak between 1 and 99999);
create unique index if not exists player_name on flick.players(lower(trim(name)));
create unique index if not exists steam_user on flick.players(lower(steam)) where steam<>'';
create table if not exists flick.members(
 uid uuid primary key references auth.users(id) on delete cascade, discord text unique not null,
 name text not null, pid uuid unique references flick.players(id),
 role text not null default 'pending' check(role in ('owner','admin','member','pending','blocked')));
alter table flick.members add column if not exists request jsonb,
 add column if not exists version bigint not null default 0,
 add column if not exists request_window timestamptz,
 add column if not exists request_count integer not null default 0;
create unique index if not exists one_owner on flick.members(role) where role='owner';
create table if not exists flick.games(
 id uuid primary key, doc jsonb not null, fingerprint text not null unique,
 created timestamptz not null default now(), by_uid uuid);
create table if not exists flick.settings(
 id int primary key check(id=1), revision bigint not null default 0, lineup jsonb, theme jsonb not null default '{}');
alter table flick.settings add column if not exists weights jsonb not null default
 '{"milestones":[[80,20,0],[70,20,10],[60,20,20],[50,20,30]],"metrics":[25,15,20,15,10,5,10]}',
 add column if not exists theme_rev bigint not null default 0;
alter table flick.settings add column if not exists seasons jsonb not null default '[]';
insert into flick.settings(id) values(1) on conflict do nothing;
create table if not exists flick.votes_legacy(
 voter uuid references flick.members(uid) on delete cascade,
 pid uuid references flick.players(id), val smallint not null,primary key(voter,pid));
-- Nunca interpretar a antiga nota relativa ao Premier como uma nota geral.
do $migrate$
begin
 if exists(select 1 from information_schema.columns where table_schema='flick' and table_name='votes' and column_name='val' and data_type='smallint') then
  lock table flick.votes in access exclusive mode;
  insert into flick.votes_legacy select voter,pid,val from flick.votes;
  delete from flick.votes;
  alter table flick.votes alter column val type numeric using val::numeric;
 end if;
end $migrate$;
create table if not exists flick.votes(
 voter uuid references flick.members(uid) on delete cascade, pid uuid references flick.players(id),
 val numeric not null, primary key(voter,pid));
alter table flick.votes drop constraint if exists fv_valid_vote;
alter table flick.votes add constraint fv_valid_vote check(val between 0 and 10 and val*2=trunc(val*2));
alter table flick.players enable row level security;
alter table flick.members enable row level security;
alter table flick.votes enable row level security;
alter table flick.votes_legacy enable row level security;
alter table flick.games enable row level security;
alter table flick.settings enable row level security;
revoke all on all tables in schema flick from public,anon,authenticated;

create or replace function flick.steam(s text) returns text language plpgsql immutable set search_path='' as $$
declare raw text:=trim(coalesce(s,'')); matched text[];
begin
 if raw='' then return ''; end if;
 matched:=regexp_match(raw,'^https://(?:www\.)?steamcommunity\.com/(profiles/[0-9]{17}|id/[A-Za-z0-9_-]{1,90})/?(?:[?#][^[:space:]]*)?$','i');
 if matched is null or length(raw)>512 then raise exception 'Informe o link completo do perfil Steam.'; end if;
 return 'https://steamcommunity.com/'||lower(matched[1]);
end $$;

create or replace function flick.check_photo(s text) returns text language plpgsql immutable set search_path='' as $$
begin
 if s is null or s='' then return ''; end if;
 if length(s)>420060 or not (s~'^https://avatars(\.(akamai|cloudflare|fastly))?\.steamstatic\.com/[a-zA-Z0-9_-]+\.(png|jpg|webp)$'
    or s~'^data:image/(webp|png|jpeg);base64,[A-Za-z0-9+/]+=*$') then raise exception 'Foto inválida ou muito grande.'; end if;
 return s;
end $$;

create or replace function flick.rating_num(x jsonb) returns int language plpgsql immutable set search_path='' as $$
begin
 if x is null or x='null'::jsonb then return null; end if;
 if jsonb_typeof(x)<>'number' or x::text!~'^[1-9][0-9]{0,4}$' then raise exception 'Use valores inteiros de 1 a 99.999 ou deixe em branco.'; end if;
 return x::int;
end $$;

create or replace function flick.valid_row(a jsonb,n int) returns boolean language plpgsql immutable set search_path='' as $$
begin
 if jsonb_typeof(a) is distinct from 'array' then return false; end if;
 if jsonb_array_length(a)<>n or exists(select 1 from jsonb_array_elements(a) x where jsonb_typeof(x)<>'number' or x::text!~'^[0-9]{1,3}$') then return false; end if;
 return (select sum(x::int)=100 from jsonb_array_elements(a) x);
end $$;

-- Aprovação atômica com novo cadastro ou associação a convidado. O perfil existente prevalece.
create or replace function flick.attach(who uuid, target uuid, chosen text) returns void language plpgsql set search_path='' as $$
declare m flick.members; p flick.players; q jsonb; url text;
begin
 select * into strict m from flick.members where uid=who and role='pending' for update;
 q:=m.request; url:=flick.steam(q->>'steam');
 if url='' or q is null then raise exception 'Aguarde o envio do perfil Steam.'; end if;
 if target is null then
  target:=gen_random_uuid();
  insert into flick.players(id,name,steam,elo,peak)
  values(target,trim(q->>'name'),url,flick.rating_num(q->'elo'),flick.rating_num(q->'peak'));
 else
  select * into p from flick.players where id=target and not archived for update;
  if not found or exists(select 1 from flick.members where pid=target) then raise exception 'O perfil já está vinculado ou indisponível.'; end if;
  if p.steam<>'' and flick.steam(p.steam)<>url then raise exception 'A Steam não coincide. Confira os dois links antes de aprovar.'; end if;
  update flick.players set steam=url,elo=coalesce(elo,flick.rating_num(q->'elo')),peak=coalesce(peak,flick.rating_num(q->'peak')) where id=target;
 end if;
 update flick.members set role=chosen,pid=target,request=null,version=version+1 where uid=who;
end $$;

-- Apenas o operador do banco pode designar o primeiro dono, após conferir o ID.
create or replace function flick.owner(discord_id text) returns void language plpgsql set search_path='' as $$
declare m flick.members; target uuid;
begin
 perform 1 from flick.settings where id=1 for update;
 if exists(select from flick.members where role='owner') then raise exception 'Já existe um responsável.'; end if;
 select * into m from flick.members where discord=discord_id and role='pending';
 if not found or m.request is null then raise exception 'Entre pelo Discord, envie a Steam e confira o ID.'; end if;
 select id into target from flick.players where lower(steam)=m.request->>'steam' and steam<>'';
 perform flick.attach(m.uid,target,'owner');
 update flick.settings set revision=revision+1;
end $$;

-- Explicitar os campos impede que novas colunas internas sejam publicadas automaticamente.
create or replace function flick.member_view(m flick.members) returns jsonb
language sql stable set search_path='' as $$
 select jsonb_build_object('uid',m.uid,'discord',m.discord,'name',m.name,'pid',m.pid,
    'role',m.role,'request',m.request,'version',m.version)
$$;

-- Uma sala do grupo. Versão protege edições do ADM. Rodada separa salas sucessivas.
alter table flick.settings add column if not exists lobby jsonb;
update flick.settings set lobby=jsonb_build_object('version',0,'round',0,'rules','[]'::jsonb,
 'ids',coalesce(lineup#>'{sides,0}','[]'::jsonb)||coalesce(lineup#>'{sides,1}','[]'::jsonb)) where lobby is null;
alter table flick.settings alter column lobby set default '{"version":0,"round":0,"ids":[],"rules":[]}';
alter table flick.settings alter column lobby set not null;

create or replace function flick.available(player text) returns boolean
language sql stable set search_path='' as $$
 select exists(select 1 from flick.players p where p.id::text=player and not p.archived and
   not exists(select from flick.members m where m.pid=p.id and m.role='blocked'))
$$;

-- Remover um perfil da sala não afeta os mapas que já jogou.
create or replace function flick.clean_lobby() returns void language plpgsql set search_path='' as $$
declare room jsonb; roster jsonb; pairs jsonb;
begin
 select lobby into room from flick.settings where id=1 for update;
 select coalesce(jsonb_agg(x order by i),'[]') into roster
  from jsonb_array_elements_text(room->'ids') with ordinality t(x,i) where flick.available(x);
 if roster=room->'ids' then return; end if;
 select coalesce(jsonb_agg(r order by i),'[]') into pairs from jsonb_array_elements(room->'rules') with ordinality t(r,i)
  where roster ? (r->>'a') and roster ? (r->>'b');
 update flick.settings set lineup=null,lobby=room||jsonb_build_object('ids',roster,'rules',pairs,
  'version',(room->>'version')::bigint+1) where id=1;
end $$;
select flick.clean_lobby();

-- Enumerar apenas um dos lados espelhados. Também funciona com vagas em aberto.
create or replace function flick.check_rules(roster text[],pairs jsonb) returns void
language plpgsql immutable set search_path='' as $$
declare cnt int:=cardinality(roster); r jsonb; i int; j int; k int; mask int;
 a int[]:='{}'; b int[]:='{}'; together boolean[]:='{}'; seen int[]:='{}'; size_ct int;
begin
 if jsonb_typeof(pairs) is distinct from 'array' or jsonb_array_length(pairs)>45 then raise exception 'Regras inválidas.'; end if;
 for r in select * from jsonb_array_elements(pairs) loop
  i:=array_position(roster,r->>'a');j:=array_position(roster,r->>'b');
  if i is null or j is null or i=j or coalesce(r->>'kind','') not in ('same','apart')
   or r-array['a','b','kind']<>'{}'::jsonb then raise exception 'Regra inválida. Escolha duas pessoas da sala.'; end if;
  k:=least(i,j)*11+greatest(i,j);
  if k=any(seen) then raise exception 'Já há uma regra para essa dupla.'; end if;
  seen:=array_append(seen,k);a:=array_append(a,1<<(i-1));b:=array_append(b,1<<(j-1));together:=array_append(together,r->>'kind'='same');
 end loop;
 if cardinality(a)=0 then return; end if;
 <<candidate>>
 for mask in 1..((1<<cnt)-1) by 2 loop
  size_ct:=bit_count(mask::bit(10));
  if size_ct>5 or cnt-size_ct>5 then continue; end if;
  for k in 1..cardinality(a) loop
   if (((mask&a[k])<>0)=((mask&b[k])<>0))<>together[k] then continue candidate; end if;
  end loop;
  return;
 end loop;
 raise exception 'Essas regras impedem a formação de dois times de cinco.';
end $$;

-- Chamado somente pela API, após autenticação e bloqueio da linha de configurações.
create or replace function flick.edit_lobby(me flick.members,cmd text,arg jsonb) returns jsonb
language plpgsql set search_path='' as $$
declare room jsonb; official jsonb; op text; roster text[]; pairs jsonb; ct jsonb; tr jsonb;
 own_id text:=me.pid::text; v bigint; round_id bigint;
begin
 select lobby,lineup into room,official from flick.settings where id=1 for update;
 v:=(room->>'version')::bigint;round_id:=(room->>'round')::bigint;
 roster:=array(select jsonb_array_elements_text(room->'ids'));pairs:=room->'rules';
 op:=case when cmd='lineup' then 'confirm' else coalesce(arg->>'op','') end;
 if me.role not in ('admin','owner') and op not in ('join','leave') then raise exception 'Apenas administradores.'; end if;
 if arg->'round' is distinct from room->'round' or (op not in ('join','leave') and arg->'version' is distinct from room->'version')
  then raise exception 'A sala mudou. Confira novamente.'; end if;
 if official is not null and op not in ('reset','open') then raise exception 'A formação já foi confirmada. Peça ao ADM para reabrir a sala.'; end if;
 if op in ('join','leave') then
  if own_id is null or not flick.available(own_id) then raise exception 'Vincule um jogador ativo para participar.'; end if;
  if (own_id=any(roster))=(op='join') then return jsonb_build_object('lobby',room,'lineup',official); end if;
  if op='leave' then roster:=array_remove(roster,own_id);
  elsif cardinality(roster)>=10 then raise exception 'A sala está cheia.';
  else roster:=array_append(roster,own_id); end if;
 elsif op='set' then
  if jsonb_typeof(arg->'ids') is distinct from 'array' or jsonb_array_length(arg->'ids')>10 then raise exception 'Seleção inválida.'; end if;
  roster:=array(select jsonb_array_elements_text(arg->'ids'));
  if cardinality(roster)<>(select count(distinct x) from unnest(roster) x) or
   exists(select from unnest(roster) x where not flick.available(x)) then raise exception 'Seleção inválida. Confira os jogadores disponíveis.'; end if;
 elsif op='rules' then
  pairs:=arg->'rules'; perform flick.check_rules(roster,pairs);
 elsif op='reset' then
  roster:='{}';pairs:='[]';official:=null;round_id:=round_id+1;
 elsif op='open' and official is not null then
  official:=null;round_id:=round_id+1;
 elsif cmd='lineup' then
  if coalesce(arg->>'mode','') not in ('mix','premier','notes','random','manual') then raise exception 'Modo inválido.'; end if;
  ct:=arg#>'{sides,0}';tr:=arg#>'{sides,1}';
  if cardinality(roster)<>10 or jsonb_typeof(arg->'sides') is distinct from 'array' or jsonb_array_length(arg->'sides')<>2
   or jsonb_typeof(ct) is distinct from 'array' or jsonb_typeof(tr) is distinct from 'array'
   or jsonb_array_length(ct)<>5 or jsonb_array_length(tr)<>5 or
   exists(select from unnest(roster) x where not flick.available(x) or not ((ct||tr) ? x))
   then raise exception 'Confira os dez jogadores da sala.'; end if;
  if exists(select from jsonb_array_elements(pairs) r where
    ((ct ? (r->>'a'))=(ct ? (r->>'b')))<>(r->>'kind'='same'))
   then raise exception 'A escalação desrespeita as regras da sala.'; end if;
  official:=jsonb_build_object('sides',arg->'sides','mode',arg->>'mode','time',clock_timestamp());
 else raise exception 'Operação de sala inválida.';
 end if;
 if op in ('leave','set') then
  select coalesce(jsonb_agg(r order by i),'[]') into pairs from jsonb_array_elements(pairs) with ordinality t(r,i)
   where (r->>'a')=any(roster) and (r->>'b')=any(roster);
 end if;
 room:=jsonb_build_object('version',v+1,'round',round_id,'ids',roster,'rules',pairs);
 update flick.settings set lobby=room,lineup=official where id=1;
 return jsonb_build_object('lobby',room,'lineup',official);
end $$;


-- Séries mantêm os identificadores dos mapas na ordem de jogo.
alter table flick.settings add column if not exists series jsonb not null default '[]';

create or replace function flick.save_series(doc jsonb, remove_id text default null) returns void
language plpgsql set search_path='' as $$
declare current_list jsonb; rest jsonb; prior jsonb; sid text; best int; wins_a int:=0;wins_b int:=0;
 entry jsonb; result jsonb; first_side int; x text; p text; pool text[]:='{}'; used text[]:='{}';
 tracked jsonb:='{}'; j int; k int; na int; nb int; finished boolean:=false;
begin
 select series into current_list from flick.settings where id=1 for update;
 sid:=coalesce(remove_id,doc->>'id');
 if sid is null or sid<>(sid::uuid)::text then raise exception 'Identificador da série inválido.'; end if;
 select a into prior from jsonb_array_elements(current_list) a where a->>'id'=sid;
 select coalesce(jsonb_agg(a order by i),'[]') into rest from jsonb_array_elements(current_list) with ordinality t(a,i) where a->>'id'<>sid;
 if remove_id is not null then
  if prior is null or jsonb_array_length(prior->'maps')<>0 then raise exception 'Só é possível excluir uma série vazia.'; end if;
  update flick.settings set series=rest where id=1; return;
 end if;
 if jsonb_typeof(doc) is distinct from 'object' or doc-array['id','at','sides','maps','best','end']<>'{}'::jsonb
  or jsonb_typeof(doc->'at') is distinct from 'string' or not isfinite((doc->>'at')::timestamptz)
  or doc->'best' is null or doc->'best' not in ('1'::jsonb,'3'::jsonb,'5'::jsonb)
  or coalesce(doc->>'end','?') not in ('','stopped','draw')
  or jsonb_typeof(doc->'maps') is distinct from 'array' or jsonb_typeof(doc->'sides') is distinct from 'array'
  or jsonb_array_length(doc->'sides')<>2 or octet_length(doc::text)>5000
  then raise exception 'Série inválida.'; end if;
 best:=(doc->>'best')::int;
 if (prior is not null and (prior->'best'<>doc->'best' or prior->'at'<>doc->'at')) or
  jsonb_array_length(doc->'maps')>best or (doc->>'end'='draw' and doc->'maps'='[]')
  then raise exception 'Confira o formato e o número de mapas.'; end if;
 for entry in select * from jsonb_array_elements(doc->'maps') loop
  x:=entry->>'id';
  if finished or x is null or jsonb_typeof(entry->'flip') is distinct from 'boolean'
   or entry-array['id','flip']<>'{}'::jsonb or x=any(used)
   or exists(select from jsonb_array_elements(rest) s, jsonb_array_elements(s->'maps') m where m->>'id'=x)
   then raise exception 'Confira a ordem dos mapas e se já fazem parte de uma série.'; end if;
  select g.doc into result from flick.games g where g.id::text=x;
  if not found then raise exception 'Partida não encontrada.'; end if;
  used:=array_append(used,x);
  first_side:=case when (entry->>'flip')::boolean then 1 else 0 end;
  na:=(result->'score'->>first_side)::int;nb:=(result->'score'->>(1-first_side))::int;
  if na>nb then wins_a:=wins_a+1; elsif nb>na then wins_b:=wins_b+1; end if;
  finished:=greatest(wins_a,wins_b)>best/2 or cardinality(used)=best;
  for j in 0..1 loop
   k:=case when j=0 then first_side else 1-first_side end;
   for p in select player->>'id' from jsonb_array_elements(result->'teams'->k) player loop
    if tracked ? p and (tracked->>p)::int<>j then raise exception 'Confira a ordem A/B das equipes na série.'; end if;
    tracked:=tracked||jsonb_build_object(p,j);
   end loop;
  end loop;
 end loop;
 if finished and doc->>'end'<>'' then raise exception 'Série já decidida.'; end if;
 for j in 0..1 loop
  if jsonb_array_length(doc->'sides'->j) is distinct from 5 then raise exception 'Escolha cinco jogadores em cada equipe.'; end if;
  for p in select jsonb_array_elements_text(doc->'sides'->j) loop
   if p is null or p=any(pool) or not exists(select from flick.players where id::text=p) or
      (not finished and doc->>'end'='' and tracked ? p and (tracked->>p)::int<>j) then raise exception 'Confira as duas escalações da série.'; end if;
   pool:=array_append(pool,p);
  end loop;
 end loop;
 update flick.settings set series=jsonb_build_array(doc)||rest where id=1;
end $$;


-- A coluna doc contém os resultados. O arquivo de replay nunca é solicitado pela API.
alter table flick.games add column if not exists trace text;
create unique index if not exists unique_replay on flick.games ((doc#>>'{demo,hash}')) where doc ? 'demo';

create or replace function flick.map_code(t text) returns text language sql immutable set search_path='' as $$
 select regexp_replace(regexp_replace(regexp_replace(lower(trim(coalesce(t,''))),'^de_',''),'[[:space:]_-]','','g'),'^dustii$','dust2')
$$;

create or replace function flick.game_key(g jsonb) returns text language sql immutable set search_path='' as $$
 with sides as (
  select j,(g->'score'->>j)||'/'||string_agg((x->>'id')||':'||coalesce(x->>'k','')||':'||
   coalesce(x->>'a','')||':'||coalesce(x->>'d',''),',' order by x->>'id') as team,count(x->>'k') as n
  from generate_series(0,1) j,jsonb_array_elements(g->'teams'->j) x group by j
 )
 select md5(flick.map_code(g->>'map')||'/'||string_agg(team,'|' order by team)||case when sum(n)=10 then '' else g->>'at' end)
 from sides
$$;

create or replace function flick.check_demo(g jsonb) returns void language plpgsql set search_path='' as $$
declare d jsonb:=g->'demo'; old_doc jsonb; ev jsonb; i int; side int; rounds int; p jsonb;
 sid text; pid text; seen text[]:='{}'; recorded text;
begin
 select doc into old_doc from flick.games where id=(g->>'id')::uuid;
 if old_doc ? 'demo' and not coalesce((old_doc#>'{demo,adv}') is null and d ? 'adv' and d->>'hash'=old_doc#>>'{demo,hash}',false) and (d is distinct from old_doc->'demo' or g->'teams' is distinct from old_doc->'teams')
 then raise exception 'A demo desta partida já foi registrada.'; end if;
 for p in select jsonb_array_elements((g->'teams'->0)||(g->'teams'->1)) loop
  sid:=p->>'steamId';pid:=p->>'id';
  if p ? 'steamId' then
   if jsonb_typeof(p->'steamId') is distinct from 'string' or sid!~'^[0-9]{17}$' or sid=any(seen) then raise exception 'SteamID inválido ou repetido.'; end if;
   if exists(select from flick.players a where a.steam~'/profiles/[0-9]{17}$' and
     (a.id::text=pid)<>(right(a.steam,17)=sid))
     or exists(select from flick.games a,jsonb_array_elements((a.doc->'teams'->0)||(a.doc->'teams'->1)) b
       where a.id::text<>g->>'id' and b ? 'steamId' and (b->>'id'=pid)<>(b->>'steamId'=sid))
    then raise exception 'O SteamID não corresponde ao vínculo confirmado.'; end if;
   seen:=array_append(seen,sid);
  end if;
  if p->>'dmg' is not null and (jsonb_typeof(p->'dmg')<>'number' or (p->>'dmg')!~'^[0-9]{1,7}$') or
     p->>'headshots' is not null and (jsonb_typeof(p->'headshots')<>'number' or (p->>'headshots')!~'^[0-9]{1,4}$')
     then raise exception 'Estatística fora do intervalo.'; end if;
 end loop;
 if d is null then return; end if;
 rounds:=(g->'score'->>0)::int+(g->'score'->>1)::int;
 if jsonb_typeof(d) is distinct from 'object' or d-array['hash','map','rounds','events','adv']<>'{}'::jsonb
  or jsonb_typeof(d->'hash') is distinct from 'string' or (d->>'hash')!~'^[0-9a-f]{64}$'
  or d->'rounds' is distinct from to_jsonb(rounds) or d->>'map' is distinct from flick.map_code(g->>'map') or d->>'map'=''
  or jsonb_typeof(d->'events') is distinct from 'array' or jsonb_array_length(d->'events') not between 1 and 2500
  then raise exception 'Confira o mapa, as rodadas e a análise da demo.'; end if;
 if d ? 'adv' then
  if d#>'{adv,v}' is distinct from '1'::jsonb
   or jsonb_typeof(d#>'{adv,flip}') is distinct from 'boolean'
   or jsonb_typeof(d#>'{adv,motion}') is distinct from 'boolean'
   or jsonb_typeof(d#>'{adv,step}') is distinct from 'number'
   or (d#>>'{adv,step}')::numeric not between 0.001 and 1
   or jsonb_array_length(d#>'{adv,frames}') is distinct from rounds
   or jsonb_array_length(d#>'{adv,kills}') is distinct from jsonb_array_length(d->'events')
   or exists(select from jsonb_array_elements(d#>'{adv,kills}') k where jsonb_array_length(k) is distinct from 7 or jsonb_typeof(k->0) is distinct from 'string' or
      exists(select from jsonb_array_elements(k) with ordinality z(v,n) where n>1 and jsonb_typeof(v)<>'number'))
   then raise exception 'Dados de análise inválidos.'; end if;
  i:=0;
  for ev in select jsonb_array_elements(d#>'{adv,frames}') loop
   i:=i+1;
   if ev->'n' is distinct from to_jsonb(i) or jsonb_array_length(ev->'players') is distinct from 10
    or jsonb_typeof(ev->'grenades') is distinct from 'array' or ev->>'win' not in ('2','3')
    or jsonb_typeof(ev->'start') is distinct from 'number' or jsonb_typeof(ev->'end') is distinct from 'number'
    or ev->'win' is null or ev->'win' not in ('2','3') or (ev->>'end')::numeric<(ev->>'start')::numeric
    or (select count(*) from jsonb_array_elements(ev->'players') ply where ply->0='2')<>5
    or exists(select from jsonb_array_elements(ev->'players') ply where
       exists(select from jsonb_array_elements(ply) with ordinality z(v,n) where n<=12 and jsonb_typeof(v)<>'number') or
       exists(select from jsonb_array_elements(ply->12) w where jsonb_array_length(w)<>2 or jsonb_typeof(w->0)<>'string'
         or jsonb_array_length(w->1) is distinct from 3 or exists(select from jsonb_array_elements(w->1) c where jsonb_typeof(c)<>'number')) or
       exists(select from jsonb_array_elements(ply->13) it where jsonb_array_length(it)<>2 or jsonb_typeof(it->0)<>'string' or jsonb_typeof(it->1)<>'number'))
    or exists(select from jsonb_array_elements(ev->'grenades') gr where jsonb_array_length(gr)<>5 or jsonb_typeof(gr->1)<>'string'
        or exists(select from jsonb_array_elements(gr) with ordinality z(v,n) where n<>2 and jsonb_typeof(v)<>'number'))


    or exists(select from jsonb_array_elements(ev->'players') x where jsonb_array_length(x) is distinct from 14 or x->0 not in ('2','3')
     or jsonb_typeof(x->12) is distinct from 'array' or jsonb_typeof(x->13) is distinct from 'array')
    then raise exception 'Dados de rodada inválidos.'; end if;
  end loop;
 end if;

 if old_doc is not null then
  recorded:=flick.map_code(old_doc->>'map');
  if (recorded<>'' and recorded<>d->>'map') or g->'score'<>old_doc->'score' then raise exception 'Mapa ou placar diferente da partida.'; end if;
  for side in 0..1 loop
   if exists(select from jsonb_array_elements(old_doc->'teams'->side) x
    where not exists(select from jsonb_array_elements(g->'teams'->side) y where y->>'id'=x->>'id'))
    then raise exception 'A demo precisa preservar as duas equipes do registro.'; end if;
  end loop;
 end if;
 for ev in select jsonb_array_elements(d->'events') loop
  if jsonb_typeof(ev)<>'array' or jsonb_array_length(ev)<>13 then raise exception 'Evento inválido.'; end if;
  for i in 0..12 loop
   if ev->i='null' and i in (2,5,7,8,9,10,11,12) then continue; end if;
   if jsonb_typeof(ev->i)<>'number' or abs((ev->>i)::numeric)>2147483647 or
     (i<=6 and ev->>i!~'^[0-9]+$') then raise exception 'Valor de evento inválido.'; end if;
  end loop;
  if (ev->>0)::int not between 1 and rounds or (ev->>2)::int not between 0 and 9 or
     (ev->>3)::int not between 0 and 9 or (ev->>4)::int not in (0,1) or
     (ev->>5)::int not in (2,3) or (ev->>6)::int not in (2,3)
     then raise exception 'Evento fora do intervalo.'; end if;
 end loop;
end $$;


-- Chaves não saem do banco nas chamadas da aplicação.
create schema if not exists extensions;
create extension if not exists pgcrypto with schema extensions;
do $ext$ begin
 if not exists(select from pg_catalog.pg_extension e join pg_catalog.pg_namespace n on n.oid=e.extnamespace where e.extname='pgcrypto' and n.nspname='extensions') then
  raise exception 'A extensão pgcrypto precisa estar instalada no esquema extensions.';
 end if;
end $ext$;
create table if not exists flick.backup_keys(
 id integer primary key check(id=1), cipher text not null, mac bytea not null);
alter table flick.backup_keys enable row level security;
revoke all on flick.backup_keys from public,anon,authenticated;
insert into flick.backup_keys values(1,encode(extensions.gen_random_bytes(32),'hex'),extensions.gen_random_bytes(32)) on conflict do nothing;

create or replace function flick.recovery(cmd text,arg jsonb,actor uuid) returns jsonb
language plpgsql set search_path='' as $$
declare
 keys flick.backup_keys; cfg flick.settings; doc jsonb; sealed bytea; summary jsonb; b jsonb:=arg->'file';
begin
 if not exists(select from flick.members where uid=actor and role='owner') then raise exception 'Apenas o dono pode acessar os backups.';end if;
 select * into strict cfg from flick.settings where id=1 for update;
 select * into strict keys from flick.backup_keys where id=1;
 if cmd='backup' then
  doc:=jsonb_build_object('v',1,'created',now(),'owner',actor,
    'links',coalesce((select jsonb_agg(jsonb_build_array(uid,pid)) from flick.members where pid is not null),'[]'),
    'players',coalesce((select jsonb_agg(to_jsonb(p)) from flick.players p),'[]'),
    'games',coalesce((select jsonb_agg(to_jsonb(m)) from flick.games m),'[]'),
    'votes',coalesce((select jsonb_agg(to_jsonb(v)) from flick.votes v),'[]'),
    'legacy',coalesce((select jsonb_agg(to_jsonb(v)) from flick.votes_legacy v),'[]'),
    'settings',to_jsonb(cfg)-'id'-'revision'-'theme_rev');
  sealed:=extensions.pgp_sym_encrypt(doc::text,keys.cipher,'cipher-algo=aes256,compress-algo=0');
  if octet_length(sealed)>48000000 then raise exception 'Backup acima de 48 MB. Use a cópia do banco.';end if;
  return jsonb_build_object('format','FV_GROUP_1','data',replace(encode(sealed,'base64'),chr(10),''),'tag',encode(extensions.hmac(sealed,keys.mac,'sha256'),'hex'));
 end if;
 if cmd not in ('inspectBackup','restore') or b->>'format' is distinct from 'FV_GROUP_1' or b->>'data' is null then raise exception 'Arquivo de backup inválido.';end if;
 begin
  sealed:=decode(b->>'data','base64');
  if b->>'tag' is distinct from encode(extensions.hmac(sealed,keys.mac,'sha256'),'hex') then raise exception 'Arquivo alterado.';end if;
  doc:=extensions.pgp_sym_decrypt(sealed,keys.cipher)::jsonb;
 exception when others then raise exception 'Backup inválido, alterado ou de outro grupo.';end;
 if doc->>'owner' is distinct from actor::text or doc->>'v' is distinct from '1' then raise exception 'Backup de outro dono ou versão.';end if;
 if exists(select from jsonb_array_elements(doc->'links') x where not exists(select from flick.members m where m.uid::text=x->>0 and m.pid::text=x->>1)) then
  raise exception 'Os vínculos das contas mudaram desde o backup. Confira os perfis antes de restaurar.';
 end if;
 summary:=jsonb_build_object('created',doc->'created','players',jsonb_array_length(doc->'players'),'games',jsonb_array_length(doc->'games'),
    'series',jsonb_array_length(doc#>'{settings,series}'),'seasons',jsonb_array_length(doc#>'{settings,seasons}'),
    'rev',cfg.revision,'lobby',cfg.lobby->'version');
 if cmd='inspectBackup' then return summary;end if;
 if arg->>'confirm' is distinct from 'RESTAURAR' or arg->'rev' is distinct from summary->'rev' or arg->'lobby' is distinct from summary->'lobby' then
  raise exception 'Dados alterados ou confirmação ausente. Confira o backup novamente.';
 end if;
 -- Restaurar apenas dados do aplicativo. Contas, bloqueios, funções e pedidos atuais são mantidos.
 delete from flick.votes;
 delete from flick.votes_legacy;
 delete from flick.games;
 delete from flick.players p where not exists(select from flick.members m where m.pid=p.id);
 update flick.players p set steam='', name='fv-'||p.id::text where exists(select from jsonb_array_elements(doc->'players') x where x->>'id'=p.id::text);
 insert into flick.players select * from jsonb_populate_recordset(null::flick.players,doc->'players')
  on conflict(id) do update set name=excluded.name,steam=excluded.steam,elo=excluded.elo,peak=excluded.peak,photo=excluded.photo,archived=excluded.archived;
 insert into flick.games select * from jsonb_populate_recordset(null::flick.games,doc->'games');
 insert into flick.votes select * from jsonb_populate_recordset(null::flick.votes,doc->'votes');
 insert into flick.votes_legacy select * from jsonb_populate_recordset(null::flick.votes_legacy,doc->'legacy');
 update flick.settings set lineup=nullif(doc#>'{settings,lineup}','null'::jsonb),
   lobby=jsonb_set(doc#>'{settings,lobby}','{version}',to_jsonb((cfg.lobby->>'version')::bigint+1)),
   series=doc#>'{settings,series}',seasons=doc#>'{settings,seasons}',theme=doc#>'{settings,theme}',
   weights=doc#>'{settings,weights}',revision=cfg.revision+1,theme_rev=cfg.theme_rev+1 where id=1;
 perform flick.clean_lobby();
 return jsonb_build_object('ok',true);
end $$;


-- Função privada. A sessão, o ID do Discord e cada autorização são verificados no servidor.
create or replace function flick.api(cmd text, payload jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare
 claims jsonb:=auth.jwt(); u uuid:=auth.uid(); me flick.members; other flick.members; req jsonb; chosen text;
 disc text; nick text; is_admin boolean; result jsonb; item jsonb; g jsonb; val jsonb;
 pid1 uuid; finger text; n int; pids uuid[]:='{}'; j int; row1 jsonb; count1 int;
begin
 if u is null or claims->>'role' is distinct from 'authenticated' or
   claims->>'sub' is distinct from u::text or claims->>'client_id' is not null or
   coalesce(claims->>'is_anonymous','false')<>'false' or
   coalesce((claims->>'exp')::bigint,0)<=extract(epoch from now()) or
   (claims->'amr' @> '[{"method":"oauth"}]'::jsonb) is not true or
   not exists(select 1 from auth.sessions s where s.id=(claims->>'session_id')::uuid and s.user_id=u)
 then raise exception 'Sessão inválida. Entre novamente pelo Discord.'; end if;
 select i.provider_id,coalesce(nullif(i.identity_data->>'full_name',''),nullif(i.identity_data->>'user_name',''),i.identity_data->>'name',i.provider_id)
 into disc,nick from auth.identities i where i.user_id=u and i.provider='discord';
 if disc is null or disc!~'^[0-9]{15,20}$' or (select count(*) from auth.identities i where i.user_id=u)<>1 then
  raise exception 'Use uma conta exclusiva do Discord.'; end if;
 if cmd is null or cmd not in ('read','ping','request','theme','trace','personalRating','votes','access','players','game','remove','lineup','lobby','series','season','backup','inspectBackup','restore','demoError','art','weights')
    or jsonb_typeof(payload) is distinct from 'object' then raise exception 'Pedido inválido.'; end if;
 select * into me from flick.members where uid=u and discord=disc;
 if not found and cmd='read' then
  insert into flick.members(uid,discord,name) values(u,disc,left(nick,64)) on conflict do nothing;
  select * into me from flick.members where uid=u and discord=disc;
 end if;
 if me.uid is null then raise exception 'Não foi possível confirmar a conta Discord.'; end if;
 -- Descartar operações incompatíveis antes do bloqueio compartilhado.
 if cmd not in ('read','ping','theme','trace') then
  if me.role='blocked' or (me.role='pending' and cmd<>'request') then raise exception 'Acesso pendente ou bloqueado.'; end if;
  if cmd in ('backup','inspectBackup','restore') and me.role<>'owner' then raise exception 'Apenas o dono pode usar o backup.';end if;
  if me.role='member' and cmd not in ('votes','personalRating','lobby') then raise exception 'Apenas administradores.'; end if;
  if octet_length(payload::text)>(case cmd when 'art' then 850000 when 'personalRating' then 430000
     when 'inspectBackup' then 65000000 when 'restore' then 65000000 when 'game' then 5000000 when 'players' then 5000000 when 'request' then 4096 else 32768 end)
     then raise exception 'Dados acima do limite permitido.'; end if;
  perform 1 from flick.settings where id=1 for update;
  -- Reavaliar o papel e o vínculo depois de aguardar outra escrita.
  select * into strict me from flick.members where uid=u and discord=disc;
 end if;
 is_admin:=me.role in ('owner','admin');
 if cmd='ping' then
  return jsonb_build_object('role',me.role,'version',me.version) ||
   case when me.role in ('pending','blocked') then '{}'::jsonb else (select jsonb_build_object('rev',revision,'themeRev',theme_rev) ||
    case when payload->'lobbyVersion' is distinct from lobby->'version' then jsonb_build_object('lobby',lobby,'lineup',lineup)
     else '{}'::jsonb end from flick.settings where id=1) end;
 end if;
 if cmd='request' and me.role='pending' then
  nick:=trim(payload->>'name');
  if nick is null or length(nick) not between 1 and 48 or flick.steam(payload->>'steam')='' then raise exception 'Informe apelido e Steam.'; end if;
  req:=jsonb_build_object('name',nick,'steam',flick.steam(payload->>'steam'),'elo',flick.rating_num(payload->'elo'),'peak',flick.rating_num(payload->'peak'));
  if me.request is distinct from req then
   if me.request_window is null or me.request_window<=now()-interval '60 seconds' then
    me.request_window:=now(); me.request_count:=0;
   end if;
   if me.request_count>=5 then raise exception 'Muitas alterações. Aguarde um minuto antes de editar o pedido.'; end if;
   update flick.members set request=req,version=version+1,
    request_window=me.request_window,request_count=me.request_count+1 where uid=u;
   update flick.settings set revision=revision+1;
  end if;
  return '{"ok":true}';
 end if;
 if me.role in ('blocked','pending') then
  if cmd='read' then return jsonb_build_object('me',case when me.role='blocked' then
   jsonb_build_object('role',me.role,'version',me.version) else flick.member_view(me) end); end if;
  raise exception 'Acesso pendente ou bloqueado.';
 end if;
 if cmd in ('backup','inspectBackup','restore') then
  if me.role<>'owner' then raise exception 'Apenas o dono pode usar o backup.';end if;
  return flick.recovery(cmd,payload,u);
 end if;
 if cmd='trace' then return (select to_jsonb(trace) from flick.games where id=(payload->>'id')::uuid); end if;
 if cmd='theme' then return (select theme from flick.settings where id=1); end if;
 if cmd='read' then
  select jsonb_build_object('me',flick.member_view(me),'rev',s.revision,'lineup',s.lineup,'lobby',s.lobby,'series',s.series,'seasons',s.seasons,'frWeights',s.weights,'themeRev',s.theme_rev,
   'oldBallots',exists(select from flick.votes_legacy l where l.voter=u) and not exists(select from flick.votes v where v.voter=u),
   'users',case when is_admin then (select coalesce(jsonb_agg(flick.member_view(m) order by m.name),'[]') from flick.members m where m.role<>'pending' or m.request is not null) else '[]'::jsonb end,
   'players',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'name',p.name,'elo',p.elo,'peak',p.peak,'steam',p.steam,
      'photo',p.photo,'archived',p.archived,'mine',v.mine,'rating',v.rating,'votes',v.num,
      'available',flick.available(p.id::text),'guest',not exists(select from flick.members m where m.pid=p.id)) order by p.name),'[]')
    from flick.players p cross join lateral (
     select max(b.val) filter(where b.voter=u) as mine, count(*) as num,
      case when count(*)>=5 then percentile_cont(0.5) within group(order by b.val::float8) end as rating
     from flick.votes b join flick.members a on a.uid=b.voter
     where b.pid=p.id and a.role in ('owner','admin','member') and a.pid is not null and a.pid<>p.id
    ) v),
   'games',(select coalesce(jsonb_agg(m.doc order by (m.doc->>'at')::timestamptz desc nulls last,m.created desc),'[]') from flick.games m)
  ) into result from flick.settings s where s.id=1;
  return result;
 end if;
 if cmd='players' and payload ? 'rev' and payload->'rev' is distinct from (select to_jsonb(revision) from flick.settings where id=1) then
  raise exception 'Os perfis mudaram. Feche a edição e atualize o grupo antes de salvar.';end if;
 if (cmd='series' or payload ? 'series' or cmd in ('game','remove','demoError') and payload ? 'rev') and
   (payload->'rev' is distinct from (select to_jsonb(revision) from flick.settings where id=1)) then
   raise exception 'Os dados do grupo mudaram. Atualize e confira a série.'; end if;
 if cmd in ('lobby','lineup') then
  result:=flick.edit_lobby(me,cmd,payload);
  if cmd='lineup' and payload ? 'series' then
   if not is_admin or payload#>'{series,sides}' is distinct from payload->'sides' or payload#>'{series,maps}' is distinct from '[]'::jsonb
    then raise exception 'Confira a escalação da série.'; end if;
   perform flick.save_series(payload->'series');update flick.settings set revision=revision+1;
  end if;
  return result;
 end if;
 if cmd='votes' then
  if me.pid is null then raise exception 'Vincule seu jogador primeiro.'; end if;
  if jsonb_typeof(payload->'votes') is distinct from 'array' then raise exception 'Votos inválidos.'; end if;
  for item in select * from jsonb_array_elements(payload->'votes') loop
   pid1:=(item->>'pid')::uuid;
   if pid1=me.pid or not exists(select from flick.players where id=pid1 and not archived) then raise exception 'Voto inválido.'; end if;
   if item->'val'='null'::jsonb then delete from flick.votes where voter=u and pid=pid1;
   elsif jsonb_typeof(item->'val')='number' then
    insert into flick.votes values(u,pid1,(item->>'val')::numeric)
    on conflict(voter,pid) do update set val=excluded.val;
   else raise exception 'Nota inválida.'; end if;
  end loop;
 elsif cmd='personalRating' and me.pid is not null then
  update flick.players set elo=flick.rating_num(payload->'elo'),peak=flick.rating_num(payload->'peak'),
   photo=case when payload->'changedPhoto'='true'::jsonb then flick.check_photo(payload->>'photo') else photo end where id=me.pid;
 elsif not is_admin then raise exception 'Apenas administradores.';
 elsif cmd='season' then
  select seasons->0 into item from flick.settings where id=1;
  if payload->'rev' is distinct from (select to_jsonb(revision) from flick.settings where id=1) then raise exception 'Atualize antes de alterar a temporada.';end if;
  if payload->>'mode'='open' then
   nick:=trim(payload->>'name');
   if jsonb_typeof(payload->'name') is distinct from 'string' or length(nick) not between 1 and 52 or
    (payload->>'id') is null or (payload->>'id')::uuid::text<>payload->>'id' or (item is not null and item->>'end' is null)
    or exists(select from flick.settings s,jsonb_array_elements(s.seasons) z where lower(z->>'name')=lower(nick) or z->>'id'=payload->>'id')
    then raise exception 'Confira o nome e se há outra temporada aberta.'; end if;
   if payload ? 'start' and (not coalesce(isfinite((payload->>'start')::timestamptz),false) or (payload->>'start')::timestamptz>now() or
    (payload->>'start')::timestamptz<(item->>'end')::timestamptz) then raise exception 'A data deve ser passada e não pode sobrepor outra temporada.';end if;
   update flick.settings set seasons=jsonb_build_array(jsonb_build_object('id',payload->>'id','name',nick,'start',
    coalesce((payload->>'start')::timestamptz,greatest(date_trunc('minute',now()),(item->>'end')::timestamptz)),'end',null))||seasons where id=1;
  elsif payload->>'mode'='close' and payload->>'id'=item->>'id' and item->>'end' is null then
   update flick.settings set seasons=jsonb_set(seasons,'{0,end}',to_jsonb(now())) where id=1;
  else raise exception 'Confira a temporada ativa.'; end if;

 elsif cmd='weights' and me.role='owner' then
  if jsonb_typeof(payload->'milestones') is distinct from 'array' or jsonb_array_length(payload->'milestones')<>4 or
   not flick.valid_row(payload->'metrics',7) or exists(select 1 from jsonb_array_elements(payload->'milestones') r where not flick.valid_row(r,3))
   then raise exception 'Confira os pesos e as somas de 100%%.'; end if;
  if (payload#>>'{milestones,0,2}')::int <> 0 or exists (select from generate_series(1,3) as t(k) where (payload->'milestones'->k->>2)::int < (payload->'milestones'->(k-1)->>2)::int) then raise exception 'Confira a progressão do histórico.'; end if;
  update flick.settings set weights=jsonb_build_object('milestones',payload->'milestones','metrics',payload->'metrics');
 elsif cmd='access' then
  select * into other from flick.members where uid=(payload->>'uid')::uuid;
  chosen:=payload->>'role';
  if not found or chosen is null or chosen not in ('admin','member','blocked','owner','pending') then raise exception 'Conta inválida.'; end if;
  if (payload->>'version')::bigint is distinct from other.version then raise exception 'O pedido mudou. Atualize a página e confira de novo.'; end if;
  if other.role='owner' or chosen='owner' then
   if other.uid<>u or me.role<>'owner' or chosen<>'owner' or me.pid is not null then raise exception 'Responsável protegido.'; end if;
  end if;
  if me.role<>'owner' and (other.role not in ('pending','member') or chosen not in ('member','blocked')) then raise exception 'Apenas o dono gerencia administradores e desbloqueios.'; end if;
  if other.role='pending' and chosen='member' then
   if coalesce(payload->>'pid','')='' and payload->'create' is distinct from 'true'::jsonb then raise exception 'Escolha o perfil.'; end if;
   perform flick.attach(other.uid,(payload->>'pid')::uuid,'member');
  elsif chosen='blocked' and other.role<>'owner' then
   update flick.members set role='blocked',version=version+1,request=null where uid=other.uid;
  elsif other.role='blocked' and other.pid is null and chosen='pending' then
   update flick.members set role='pending',version=version+1,request=null where uid=other.uid;
  else
   if other.role='pending' or chosen='pending' then raise exception 'Aprove primeiro como jogador.'; end if;
   pid1:=(payload->>'pid')::uuid;
   if pid1 is null or (pid1 is distinct from other.pid and (me.role<>'owner' or not exists(select from flick.players where id=pid1 and not archived))) then
    raise exception 'Confira o jogador e a permissão de vínculo.'; end if;
   if pid1 is distinct from other.pid then delete from flick.votes where voter=other.uid; end if;
   update flick.members set role=chosen,pid=pid1,version=version+1 where uid=other.uid;
  end if;
 elsif cmd='art' and me.role='owner' then
  update flick.settings set theme=jsonb_build_object('ct',flick.check_photo(payload->>'ct'),'tr',flick.check_photo(payload->>'tr')),theme_rev=theme_rev+1;
 elsif cmd='demoError' then
  update flick.games set doc=doc||'{"analysisError":true}'::jsonb
   where id=(payload->>'id')::uuid and not (doc ? 'demo');
 elsif cmd='series' then
  perform flick.save_series(payload->'series',payload->>'dropId');
 elsif cmd='remove' then
  if exists(select from flick.settings s,jsonb_array_elements(s.series) z,jsonb_array_elements(z->'maps') m where m->>'id'=payload->>'id')
   then raise exception 'Desvincule o mapa da série antes de excluir.'; end if;
  delete from flick.games where id=(payload->>'id')::uuid;
 elsif cmd in ('players','game') then
  for item in select * from jsonb_array_elements(coalesce(payload->'players','[]'::jsonb)) loop
   insert into flick.players(id,name,elo,steam,photo,archived,peak)
   values ((item->>'id')::uuid,trim(item->>'name'),flick.rating_num(item->'elo'),flick.steam(item->>'steam'),flick.check_photo(item->>'photo'),coalesce((item->>'archived')::boolean,false),flick.rating_num(item->'peak'))
   on conflict(id) do update set name=excluded.name, elo=excluded.elo, steam=excluded.steam, photo=excluded.photo, archived=excluded.archived,peak=excluded.peak;
  end loop;
  if cmd='game' then
   g:=payload->'game';
   if jsonb_typeof(g) is distinct from 'object' or octet_length(g::text)>1200000 or
     g-array['id','at','map','teams','score','demo']<>'{}'::jsonb or
     jsonb_typeof(g->'map') is distinct from 'string' or
     jsonb_typeof(g->'at') is distinct from 'string' or not isfinite((g->>'at')::timestamptz)
     then raise exception 'Formato de partida inválido.'; end if;
   if jsonb_array_length(g->'teams') is distinct from 2 or jsonb_array_length(g->'score') is distinct from 2 or
     coalesce(length(g->>'map'),100)>50 or (g->>'at')::timestamptz is null then raise exception 'Partida incompleta.'; end if;
   for j in 0..1 loop
    if jsonb_typeof(g->'score'->j) is distinct from 'number' or (g->'score'->>j)::int not between 0 and 999 or jsonb_array_length(g->'teams'->j) is distinct from 5 then raise exception 'Placar ou equipe inválida.'; end if;
    for row1 in select * from jsonb_array_elements(g->'teams'->j) loop
     if jsonb_typeof(row1) is distinct from 'object' or
       row1-array['id','name','elo','k','a','d','mvp','hs','adr','score','steamId','dmg','headshots','kast','openingKills','openingDeaths','clutchWins','clutchAttempts']<>'{}'::jsonb or
       jsonb_typeof(row1->'name') is distinct from 'string' or length(row1->>'name') not between 1 and 96
       then raise exception 'Formato de jogador inválido.'; end if;
     perform flick.rating_num(row1->'elo');
     pid1:=(row1->>'id')::uuid;
     if pid1::text is distinct from row1->>'id' then raise exception 'Identificação inválida.'; end if;
     if pid1=any(pids) or not exists(select from flick.players where id=pid1) then raise exception 'Confira os dez jogadores.'; end if;
     pids:=array_append(pids,pid1);
     foreach nick in array array['k','a','d','hs','mvp','score','adr','kast','openingKills','openingDeaths','clutchWins','clutchAttempts'] loop
      if row1->>nick is not null and (jsonb_typeof(row1->nick)<>'number' or (row1->>nick)::numeric not between 0 and (case when nick in ('hs','kast') then 100 else 9999 end)
        or (nick not in ('adr','kast') and (row1->>nick)!~'^[0-9]+$')) then raise exception 'Estatística fora do intervalo.'; end if;
     end loop;
    end loop;
   end loop;
   if g->>'id' is distinct from ((g->>'id')::uuid)::text then raise exception 'Identificação inválida.'; end if;
   if (g->'score'->>0)::int+(g->'score'->>1)::int=0 then raise exception 'Informe o placar final.'; end if;
   perform flick.check_demo(g);
   finger:=flick.game_key(g);
   if exists(select from flick.games a where a.id::text<>g->>'id' and flick.game_key(a.doc)=finger) then
    raise exception 'Esta partida já está no histórico.'; end if;
   insert into flick.games(id,doc,fingerprint,by_uid) values((g->>'id')::uuid,g,finger,u)
   on conflict(id) do update set doc=excluded.doc,fingerprint=excluded.fingerprint,by_uid=u;
   if not (payload ? 'trace') and coalesce((g#>>'{demo,adv,motion}')::boolean,false) and
      exists(select from flick.games m where m.id=(g->>'id')::uuid and m.trace is not null) then
     null;
   else
   if (payload ? 'trace')<>coalesce((g#>>'{demo,adv,motion}')::boolean,false) or (payload ? 'trace' and
    (jsonb_typeof(payload->'trace') is distinct from 'string' or length(payload->>'trace') not between 20 and 3200000
     or (payload->>'trace')!~'^H4sI[A-Za-z0-9+/=]+$')) then raise exception 'Trajetória inválida.'; end if;
   update flick.games set trace=payload->>'trace' where id=(g->>'id')::uuid;
   end if;
   if payload ? 'series' then
    perform flick.save_series(payload->'series');
   end if;
   select z into item from flick.settings st,jsonb_array_elements(st.series) z,jsonb_array_elements(z->'maps') m where m->>'id'=g->>'id';
   if found then perform flick.save_series(item); end if;
  end if;
 else raise exception 'Operação desconhecida.';
 end if;
 if cmd in ('access','players','game') then perform flick.clean_lobby(); end if;
 update flick.settings set revision=revision+1;
 return '{"ok":true}'::jsonb;
end $$;

-- A API pública é invocadora. Os privilégios elevados ficam no esquema interno.
revoke all on all functions in schema flick from public,anon,authenticated;
grant usage on schema flick to authenticated;
grant execute on function flick.api(text,jsonb) to authenticated;
create or replace function public.fv_api(cmd text,payload jsonb default '{}') returns jsonb
language sql volatile security invoker set search_path='' as $$
 select flick.api(cmd,payload)
$$;
revoke all on function public.fv_api(text,jsonb) from public,anon,authenticated;
grant execute on function public.fv_api(text,jsonb) to authenticated;
notify pgrst,'reload schema';
commit;
