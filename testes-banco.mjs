import {PGlite} from '@electric-sql/pglite';
import {pgcrypto} from '@electric-sql/pglite/contrib/pgcrypto';
import fs from 'node:fs';
import assert from 'node:assert/strict';
const sql=fs.readFileSync(new URL('./supabase.sql',import.meta.url),'utf8');
const id=n=>'10000000-0000-4000-8000-'+String(n).padStart(12,'0');
const sess=n=>id(100+n),disc=n=>'90000000000000000'+n;
const steam=n=>'https://steamcommunity.com/id/teste'+n;
const setup=async()=>{
 const db=new PGlite({extensions:{pgcrypto}});
 await db.exec("create role anon;create role authenticated;create schema auth;create table auth.users(id uuid primary key);create table auth.sessions(id uuid,user_id uuid);create table auth.identities(provider text,provider_id text,user_id uuid,identity_data jsonb);create function auth.uid() returns uuid language sql as $$ select current_setting('test.claim')::uuid $$;create function auth.jwt() returns jsonb language sql as $$ select current_setting('test.jwt')::jsonb $$;");
 for(let n=1;n<=12;n++){
  await db.query("insert into auth.users values($1)",[id(n)]);
  await db.query("insert into auth.sessions values($1,$2)",[sess(n),id(n)]);
  await db.query("insert into auth.identities values('discord',$1,$2,$3)",[disc(n),id(n),JSON.stringify({full_name:'Amigo'+n})])
 }
 return db;
};
const db=await setup();
const call=async(n,cmd,obj={},method='oauth',claims={})=>{
 await db.query("select set_config('test.claim',$1,false),set_config('test.jwt',$2,false)",[id(n),JSON.stringify({sub:id(n),role:'authenticated',exp:Math.floor(Date.now()/1000)+3600,session_id:sess(n),amr:[{method}],...claims})])
 await db.exec('set role authenticated');
 try{return (await db.query("select public.fv_api($1,$2) as v",[cmd,JSON.stringify(obj)])).rows[0].v}
 finally{await db.exec('reset role')}
}
const read=n=>call(n,'read');
const join=async(n,st=steam(n))=>{
 const r=await read(n);assert.deepEqual(Object.keys(r),['me']);assert.equal(r.me.role,'pending');
 return call(n,'request',{name:'Player'+n,elo:10000+n,peak:20500,steam:st})
}
const grant=(n,uid,role,pid=null,version=1)=>call(n,'access',{uid:id(uid),role,pid,version,create:!pid});
const failed=async(e,p)=>assert.rejects(e,p);
if(process.argv[2]==='--sala'){

// O navegador é interceptado pelo Playwright. O SQL de sala roda no banco temporário.
const {createInterface}=await import('node:readline');
try{
 await db.exec(sql);
 await join(1);await db.query('select flick.owner($1)',[disc(1)]);
 for(let i=2;i<=10;i++){await join(i);await grant(1,i,'member')}
 process.stdout.write('pronto\n');
 for await(const line of createInterface({input:process.stdin})){
  const {n,cmd,payload}=JSON.parse(line);
  try{process.stdout.write(JSON.stringify({data:await call(n,cmd,payload)})+'\n')}
  catch(e){process.stdout.write(JSON.stringify({error:e.message})+'\n')}
 }
}finally{await db.close()}


}else{
try{
 await db.exec(sql);await db.exec(sql);
 await join(1);await db.query('select flick.owner($1)',[disc(1)]);
 const a=await read(1);assert.equal(a.me.role,'owner');assert.equal(a.players[0].peak,20500);assert.equal(a.me.pid,a.players[0].id);
 console.log('OK instalação, reaplicação e primeiro acesso');
 const guest=id(700);
 await call(1,'players',{players:[{id:guest,name:'Convidado',elo:13000,steam:steam(2)}]});
 await join(2,steam(2)+'/');await grant(1,2,'member',guest);const r=await read(2);
 assert.equal(r.me.pid,guest);assert.equal(r.players.length,2);assert.equal(r.players.find(p=>p.id===guest).elo,13000);
 await grant(1,2,'admin',guest,2);assert.equal((await read(2)).me.role,'admin');
 console.log('OK convidado, mesmo ID, dados preservados e promoção');
 for(let n=3;n<=10;n++){await join(n);await grant(2,n,'member')}
 const all=await read(3);assert.equal(all.users.length,0);assert.equal(all.players.length,10);

 {
 const open={name:'Primeira',mode:'open',rev:(await read(1)).rev,id:id(911)};
 await failed(call(3,'season',open),/administradores/);
 await call(2,'season',open);
 const period=(await read(3)).seasons[0];assert.equal(period.name,open.name);assert.equal(period.end,null);
 await failed(call(1,'season',{...open,rev:(await read(1)).rev,id:id(912),name:'Segunda'}),/temporada/);
 await call(2,'season',{mode:'close',id:period.id,rev:(await read(1)).rev});
 assert.ok((await read(3)).seasons[0].end);
 await failed(call(1,'season',{...open,rev:(await read(1)).rev,id:id(912),name:'Nova',start:'2000-01-01'}),/data/);
 console.log('OK temporadas, restrições, sobreposição e preservação')
 }


 const vote=(n,val)=>call(n,'votes',{votes:[{pid:guest,val}]});
 for(const n of [3,4,5,6])await vote(n,n+0.5);
 const player=async()=> (await read(3)).players.find(p=>p.id===guest);
 assert.equal((await player()).rating,null);await vote(7,10);
 assert.equal((await player()).rating,5.5);assert.equal((await player()).mine,3.5);
 await vote(7,null);assert.equal((await player()).votes,4);
 await failed(vote(3,6.25),/fv_valid_vote/);await failed(vote(2,5),/Voto/);
 console.log('OK mediana, quórum, privacidade e validação');
 await call(3,'personalRating',{elo:8800,peak:16400,changedPhoto:false});
 assert.equal((await read(3)).players.find(p=>p.id===all.me.pid).elo,8800);
 const w=a.frWeights;w.milestones[0]=[65,35,0];await call(1,'weights',w);
 assert.deepEqual((await read(4)).frWeights,w);
 await failed(call(2,'weights',w),/Operação|dono/);
 await failed(call(1,'weights',{...w,metrics:[1]}),/pesos/);
 await failed(call(1,'weights',{...w,milestones:[[10,10,80],...w.milestones.slice(1)]}),/histórico/);
 console.log('OK Premier, pico e regras dos pesos');
 const teams=[0,5].map(start=>all.players.slice(start,start+5).map(p=>({id:p.id,name:p.name,k:5,a:2,d:3,adr:null})));
 const game={id:id(999),map:'Exemplo',score:[13,8],teams,at:'2026-12-01T00:00:00Z'};
 await call(2,'game',{game,players:[]});await call(2,'lobby',{op:'set',ids:teams.flat().map(x=>x.id),round:0,version:0});
 await call(2,'lineup',{round:0,version:1,sides:teams.map(t=>t.map(x=>x.id)),mode:'mix'});
 assert.equal((await read(4)).games[0].teams.flat().find(x=>x.id===guest).name,'Convidado');
 await grant(2,3,'blocked',all.me.pid,2);assert.equal((await read(3)).me.role,'blocked');
 await grant(1,3,'member',all.me.pid,3);assert.equal((await read(3)).me.pid,all.me.pid);
 await join(11);await join(11,steam(12));
 await failed(grant(2,11,'member',null,1),/mudou/);
 await grant(2,11,'blocked',null,2);await grant(1,11,'pending',null,3);
 assert.equal((await read(11)).me.request,null);
 console.log('OK partida, escalação, bloqueio, restauração e revisão de pedidos');

 const visible=async (s,params=[])=> (await db.query(s,params)).rows;
 const tables=await visible(`select relname,relrowsecurity,
   has_table_privilege('anon',oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE') ax,
   has_table_privilege('authenticated',oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE') ux
   from pg_class where relnamespace='flick'::regnamespace and relkind='r'`);
 assert.equal(tables.length,7);
 assert.ok(tables.every(t=>t.relrowsecurity&&!t.ax&&!t.ux));
 const funcs=await visible(`select proname,prosecdef,has_function_privilege('anon',oid,'EXECUTE') ax,
   has_function_privilege('authenticated',oid,'EXECUTE') ux,proconfig
   from pg_proc where pronamespace='flick'::regnamespace or oid='public.fv_api(text,jsonb)'::regprocedure`);
 assert.deepEqual(funcs.filter(f=>f.ux).map(f=>f.proname).sort(),['api','fv_api']);
 assert.ok(funcs.every(f=>!f.ax&&f.proconfig.some(x=>x.startsWith('search_path='))));
 assert.equal(funcs.find(f=>f.proname==='fv_api').prosecdef,false);
 await db.exec('set role anon');
 try{await failed(db.query("select public.fv_api('read')"),/permission denied/)}finally{await db.exec('reset role')}
 console.log('OK privilégios, esquema interno, RLS e acesso anônimo');
 await failed(call(12,'read',{},'password'),/Sessão/);
 for(const claims of [{sub:id(1)},{session_id:sess(1)},{session_id:null},{is_anonymous:true},{exp:1},{client_id:'app'},{role:'anon'}]){
   await failed(call(12,'read',{},'oauth',claims),/Sessão/);
 }
 await db.query("insert into auth.identities values('discord',$1,$2,'{}')",[disc(90),id(12)]);
 await failed(read(12),/exclusiva/);
 await db.query("update auth.identities set provider='email' where provider_id=$1",[disc(90)]);
 await failed(read(12),/exclusiva/);
 await db.query('delete from auth.identities where provider_id=$1',[disc(90)]);
 assert.equal((await visible('select uid from flick.members where uid=$1',[id(12)])).length,0);
 console.log('OK origem OAuth, sessão, validade, unicidade da identidade Discord');
 const q=await read(12);
 assert.deepEqual(Object.keys(q),['me']);assert.equal(q.me.role,'pending');
 assert.deepEqual(await call(12,'ping'),{role:'pending',version:0});
 for(const cmd of ['players','access','art','theme','weights','game','remove','votes','personalRating','lineup'])
   await failed(call(12,cmd),/pendente/);
 const ask=n=>call(12,'request',{steam:steam(12),name:'Novo'+n});
 await failed(ask('a'.repeat(4100)),/limite/);
 for(let n=1;n<=5;n++)await ask(n);
 await ask(5);
 await failed(ask(6),/Aguarde um minuto/);
 const latest=await read(12);
 assert.equal(latest.me.request.name,'Novo5');assert.equal(latest.me.version,5);
 assert.ok(!('request_count' in latest.me));assert.ok(!(await read(1)).users.some(m=>'request_window' in m));
 await db.query("update flick.members set request_window=now()-interval '61 seconds' where uid=$1",[id(12)]);
 await ask(6);assert.equal((await read(12)).me.version,6);
 console.log('OK isolamento do pedido, limite por conta e correção após a janela');
 for(const cmd of ['players','access','art','weights','game','remove','lineup'])
    await failed(call(3,cmd),/administradores/);
 await failed(grant(2,1,'blocked',a.me.pid,2),/protegido/);
 await failed(grant(2,4,'admin',(await read(4)).me.pid,2),/dono/);
 await failed(call(2,'art'),/Operação|dono/);
 await call(3,'personalRating',{pid:guest,elo:10900,peak:17000});
 assert.equal((await player()).elo,13000);
 assert.equal((await read(3)).players.find(p=>p.id===all.me.pid).elo,10900);
 assert.equal((await read(1)).players.find(p=>p.id===guest).mine,null);
 assert.equal((await read(4)).players.find(p=>p.id===guest).mine,4.5);
 assert.deepEqual((await read(4)).users,[]);
 console.log('OK hierarquia, vínculo do próprio Premier e voto individual protegido');
 await failed(call(2,'lineup',{round:0,version:(await read(2)).lobby.version,mode:'outro',sides:teams.map(t=>t.map(x=>x.id))}),/Modo/);
 await failed(call(2,'game',{game:{...game,extra:true}}),/Formato/);
 const copia=structuredClone(game);copia.teams[0][0].mine=4;
 await failed(call(2,'game',{game:copia}),/Formato/);
 assert.deepEqual((await read(4)).games,[game]);
 await failed(call(3,'personalRating',{elo:14000,changedPhoto:true,photo:'https://example.invalid/foto.png'}),/Foto/);
 assert.equal((await read(3)).players.find(p=>p.id===all.me.pid).elo,10900);
 console.log('OK validação de fotos e dados compartilhados, recusa sem mudança parcial');
 await grant(2,4,'blocked',(await read(4)).me.pid,2);
 assert.deepEqual(await read(4),{me:{role:'blocked',version:3}});
 assert.deepEqual(await call(4,'ping'),{role:'blocked',version:3});
 for(const cmd of ['request','players','access','art','theme','weights','game','remove','votes','personalRating','lineup'])
    await failed(call(4,cmd),/bloqueado/);
 assert.equal((await player()).votes,3);
 await db.query("delete from auth.sessions where id=$1",[sess(2)]);
 for (const cmd of ['ping','read','theme','access'])await failed(call(2,cmd),/Sessão/);
 console.log('OK bloqueio, votos suspensos e revogação de sessão de ADM');




 const demoDoc={hash:'a'.repeat(64),map:'exemplo',rounds:21,events:[[1,567,0,6,1,3,2,1.2,4,2.5,5,2,1],[2,900,null,0,0,null,3,null,null,null,1,2,3]]};
 const replay={...game,id:id(3412),map:'Exemplo',score:[11,10],teams:structuredClone(game.teams)};
 replay.teams[0][0].steamId='76561198000000001';
 const storeGame=async g=>call(1,'game',{game:g,players:[],rev:(await read(1)).rev});
 await storeGame(replay);
 await failed(call(3,'demoError',{id:replay.id}),/administradores/);
 await call(1,'demoError',{id:replay.id});
 const item=async()=> (await read(1)).games.find(x=>x.id===replay.id);
 assert.equal((await item()).analysisError,true);
 await failed(call(1,'players',{players:[],rev:-1}),/perfis mudaram/);
 const full={...replay,demo:demoDoc};
 await failed(storeGame({...full,score:[10,11]}),/placar/);
 await failed(storeGame({...full,teams:full.teams.slice().reverse()}),/equipes/);
 await failed(storeGame({...full,demo:{...demoDoc,events:[[1,2,3]]}}),/Evento/);
 await failed(storeGame({...full,demo:{...demoDoc,raw:'extra'}}),/demo/);
 assert.equal((await item()).analysisError,true);

 {
  const advanced={v:1,step:1/64,flip:false,motion:false,kills:demoDoc.events.map(()=>['ak47',0,0,0,-1,0,0]),frames:Array.from({length:demoDoc.rounds},(_,i)=>({
   n:i+1,start:6400*i,end:6400*i+4500,win:i<11?2:3,defuse:-1,plant:null,grenades:[],
   players:Array.from({length:10},(_,j)=>[j<5?2:3,0,800,0,0,0,0,0,0,0,0,0,[],[]])}))};
  const bad=structuredClone(advanced);
  bad.frames[0].players[0][12]=[['ak47',['inválido',1,2]]];
  await failed(storeGame({...full,demo:{...demoDoc,adv:bad}}),/rodada/);
  await failed(storeGame({...full,demo:{...demoDoc,adv:{...advanced,motion:true}}}),/Trajetória/);
  assert.equal((await item()).analysisError,true);
  assert.equal(await call(3,'trace',{id:full.id}),null);
  await failed(call(4,'trace',{id:full.id}),/bloqueado/);
  await failed(call(4,'backup'),/bloqueado/);
  await failed(call(12,'trace',{id:full.id}),/pendente/);
  console.log('OK análise inválida rejeitada sem alterar o placar e trajetórias restritas a aprovados')
 }


 await storeGame(full);
 assert.deepEqual(await item(),full);
 await failed(storeGame({...full,id:id(23451),teams:full.teams.slice().reverse(),score:[10,11]}),/histórico|unique/);
 await failed(storeGame({...full,id:id(23451),score:[13,8],map:'Outro',demo:{...demoDoc,map:'outro'}}),/unique/);

 {
 const readDoc=await read(1),before=await call(1,'backup');
 assert.deepEqual(Object.keys(before).sort(),['data','format','tag']);
 assert.equal(before.format,'FV_GROUP_1');
 assert.ok(!JSON.stringify(before).includes('steamcommunity.com'));
 await db.query("insert into auth.sessions values($1,$2)",[sess(2),id(2)]);
 await failed(call(2,'backup'),/dono|administradores/);
 await failed(call(5,'inspectBackup',{file:before}),/dono|administradores/);
 await failed(call(2,'restore',{file:before,confirm:'RESTAURAR'}),/dono|administradores/);
 await db.query("delete from auth.sessions where id=$1",[sess(2)]);
 await failed(call(1,'inspectBackup',{file:{...before,tag:'0'.repeat(64)}}),/inválido/);
 const first=await call(1,'inspectBackup',{file:before});
 assert.equal(first.games,readDoc.games.length);
 const myOld=await read(1);
 const individual=(await player()).mine;
 await vote(3,individual===1?2:1);
 assert.notEqual((await player()).mine,individual);
 const memberBefore=(await read(10)).me;
 await grant(1,10,'blocked',memberBefore.pid,memberBefore.version);
 await call(1,'personalRating',{elo:100,peak:20500});
 await call(1,'remove',{id:full.id});
 await failed(call(1,'restore',{file:before,confirm:'RESTAURAR',rev:first.rev,lobby:first.lobby}),/alterados/);
 assert.equal(await item(),undefined);
 const c=await call(1,'inspectBackup',{file:before});
 const payload={file:before,lobby:c.lobby,rev:c.rev};
 await failed(call(1,'restore',payload),/confirmação/);
 await db.exec(sql);
 await call(1,'restore',{...payload,confirm:'RESTAURAR'});
 const restored=await read(1);
 assert.deepEqual(restored.games,readDoc.games);assert.deepEqual(restored.seasons,readDoc.seasons);
 assert.equal((await read(10)).me.role,'blocked');
 assert.equal((await player()).mine,individual);
 await grant(1,10,'member',memberBefore.pid,memberBefore.version+1);
 assert.deepEqual((await read(1)).players,myOld.players);assert.ok(restored.rev>c.rev);
 assert.equal((await read(1)).me.role,'owner');
 await db.exec('set role authenticated');
 try{
  await failed(db.query('select * from flick.backup_keys'),/permission denied/);
  await failed(db.query("select flick.recovery('backup','{}',$1)",[id(1)]),/permission denied/)
 }finally{await db.exec('reset role')}
 console.log('OK backup cifrado, permissões, assinatura, revisão, confirmação e restauração em banco isolado')
 }


 await call(1,'remove',{id:full.id});
 console.log('OK demo, validação do complemento, erro sem perda do registro e recusa de duplicatas');


 const schedule={id:id(8001),best:3,sides:teams.map(t=>t.map(p=>p.id)),maps:[],at:game.at,end:''};
 const writeS=async series=>call(1,'series',{series,rev:(await read(1)).rev});
 const m1={...schedule,maps:[{id:game.id,flip:false}]};
 await failed(call(3,'series',{series:schedule}),/administradores/);
 await failed(writeS({...schedule,best:7}),/inválida/);
 await writeS(schedule);
 await failed(call(1,'series',{series:schedule,rev:-1}),/mudaram/);
 await writeS(m1);
 await failed(writeS({...m1,id:id(8002)}),/ordem/);
 await failed(call(1,'remove',{id:game.id}),/Desvincule/);
 await writeS({...m1,end:'stopped'});await writeS({...m1,end:'draw'});await writeS(m1);
 const game2={...game,id:id(9001),map:'Teste 2',score:[13,6]};
 const m2={...m1,maps:[...m1.maps,{id:game2.id,flip:false}]};
 const pushS=async (g,series)=>call(1,'game',{game:g,players:[],series,rev:(await read(1)).rev});
 await failed(pushS(game2,{...m2,end:'draw'}),/decidida/);
 assert.equal((await read(3)).games.length,1);
 await pushS(game2,m2);
 assert.deepEqual((await read(3)).series,[m2]);
 const game3={...game,id:id(9002),map:'Teste 3',score:[13,2]};
 await failed(pushS(game3,{...m2,maps:[...m2.maps,{id:game3.id,flip:false}]}),/ordem/);
 assert.equal((await read(3)).games.length,2);
 await writeS(schedule);
 await call(1,'series',{dropId:schedule.id,rev:(await read(1)).rev});
 await call(1,'remove',{id:game2.id});
 console.log('OK séries, permissões, interrupção, empate, resultado decisivo e reversão sem mapa excedente');


 const room=async()=> (await read(1)).lobby;
 const act=async(n,op,fields={},state)=>{const {version,round}=state||await room();return call(n,'lobby',{op,version,round,...fields})};
 const pin=async(n,sides,mode='mix',state)=>{const {version,round}=state||await room();return call(n,'lineup',{sides,mode,version,round})};
 await failed(act(4,'join'),/bloqueado/);
 await failed(act(12,'join'),/pendente/);
 await grant(1,4,'member',(await visible('select pid from flick.members where uid=$1',[id(4)]))[0].pid,3);
 await grant(1,12,'member',null,6);
 const ten=teams.flat().map(p=>p.id),gid=all.me.pid;
 await act(1,'reset');
 const initial=await room();
 assert.equal(initial.ids.length,0);
 await act(3,'join',{pid:guest},initial);
 assert.deepEqual((await room()).ids,[gid]);
 await act(3,'join',{},initial);
 await act(4,'join',{},initial);
 assert.equal((await room()).ids.length,2);
 await failed(act(1,'set',{ids:ten},initial),/mudou/);
 await failed(act(3,'set',{ids:[]}),/administradores/);
 await failed(act(3,'rules',{rules:[]}),/administradores/);
 await failed(act(3,'reset'),/administradores/);
 const pulse=await call(3,'ping',{lobbyVersion:initial.version});
 assert.deepEqual(pulse.lobby,await room());
 assert.ok(!('lobby' in await call(3,'ping',{lobbyVersion:pulse.lobby.version})));
 await act(3,'leave',{pid:guest});
 assert.ok(!(await room()).ids.includes(gid));
 console.log('OK entradas na mesma versão, atualização leve, saída e proteção contra edição antiga');
 await failed(act(1,'set',{ids:[guest,guest]}),/inválida/);
 await failed(act(1,'set',{ids:[id(3456)]}),/inválida/);
 await act(1,'set',{ids:ten});
 await failed(act(12,'join'),/cheia/);
 const rule=(i,j,kind='same')=>({a:ten[i],b:ten[j],kind});
 await failed(act(1,'rules',{rules:[rule(1,1)]}),/inválida/);
 await failed(act(1,'rules',{rules:[rule(1,2),rule(2,1,'apart')]}),/dupla/);
 await failed(act(1,'rules',{rules:[rule(0,1),rule(1,2),rule(2,0,'apart')]}),/impedem/);
 await failed(act(1,'rules',{rules:[1,2,3,4,5].map(i=>rule(0,i))}),/impedem/);
 await failed(act(1,'rules',{rules:[0,2,4,6,8].map(i=>rule(i,i+1))}),/impedem/);
 assert.deepEqual((await room()).rules,[]);
 const closed=[1,2,3,4].map(i=>rule(0,i)).concat([6,7,8,9].map(i=>rule(5,i)),rule(0,5,'apart'));
 await act(1,'rules',{rules:closed});
 console.log('OK limite de dez, perfis, grupos encadeados, conflitos e times fechados');
 const fixed=[ten.slice(0,5),ten.slice(5)];
 await failed(pin(3,fixed),/administradores/);
 await failed(pin(1,[fixed[0],fixed[0]]),/dez/);
 await failed(pin(1,[[ten[5],...ten.slice(1,5)],[ten[0],...ten.slice(6)]]),/regras/);
 const prevState=await room();
 await pin(1,fixed,'manual');
 assert.deepEqual((await read(3)).lineup.sides,fixed);
 await failed(act(3,'leave'),/confirmada/);
 await failed(pin(1,fixed,'manual',prevState),/mudou/);
 await failed(act(3,'open'),/administradores/);
 await db.exec(sql);
 assert.deepEqual((await read(1)).lineup.sides,fixed);
 await act(1,'open');
 assert.deepEqual((await room()).rules,closed);
 await failed(act(3,'leave',{},prevState),/mudou/);
 await act(3,'leave');
 assert.ok(!(await room()).rules.some(r=>r.a===gid||r.b===gid));
 await act(3,'join');
 await pin(1,fixed.slice().reverse(),'random');
 console.log('OK confirmação, trava, reaplicação do SQL, reabertura e inversão de lados');
 const archived=(await read(1)).players.find(p=>p.id===ten[0]);
 await call(1,'players',{players:[{...archived,archived:true}]});
 const cleaned=await read(3);
 assert.equal(cleaned.lineup,null);
 assert.equal(cleaned.lobby.ids.length,9);assert.ok(!cleaned.lobby.ids.includes(ten[0]));
 await failed(act(1,'set',{ids:ten}),/inválida/);
 await act(1,'reset');
 assert.equal((await read(1)).games.length,1);assert.equal((await room()).rules.length,0);
 console.log('OK remoção de arquivado e nova sala com histórico preservado');


}finally{await db.close()}
const legacy=await setup();
try{
 const v1=fs.readFileSync(new URL('./testes/base-v1.txt',import.meta.url),'utf8');
 await legacy.exec(v1);
 await legacy.query("insert into flick.players(id,name,elo) values ($1,'Veterano',14000)",[id(41)]);
 await legacy.query("insert into flick.members(uid,discord,name,role) values ($1,$2,'Dono','owner')",[id(1),disc(1)]);
 await legacy.query("insert into flick.votes values ($1,$2,7)",[id(1),id(41)]);
 await legacy.exec(sql);await legacy.exec(sql);
 const r=await legacy.query("select (select count(*) from flick.votes) now_votes,(select val from flick.votes_legacy) old,(select elo from flick.players) elo,(select role from flick.members) role");
 assert.deepEqual(r.rows[0],{now_votes:0,old:7,elo:14000,role:'owner'});
 console.log('OK migração da versão anterior, votos isolados, dono e Premier preservados');
}finally{await legacy.close()}


}
