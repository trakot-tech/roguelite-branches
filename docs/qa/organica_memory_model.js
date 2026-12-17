// QA-ORG-01-MEMORY | model, not Godot or SaveStore. Run: node docs/qa/organica_memory_model.js
function runMemoryTests(){
 const copy=x=>JSON.parse(JSON.stringify(x)),eq=(a,b)=>JSON.stringify(a)===JSON.stringify(b),isObj=x=>x!==null&&typeof x==="object"&&!Array.isArray(x),int=(x,a,b)=>Number.isInteger(x)&&x>=a&&x<=b,idx=(k,n)=>/^(0|[1-9]\d*)$/.test(k)&&int(Number(k),0,n-1),keys=(x,n)=>isObj(x)&&Object.keys(x).length===n;
 const plan={count:7,hearts:[1,3,5],links:[{from:1,to:3,valve:true},{from:3,to:5,valve:false}]};
 const context=(order=[],applied=0,p=plan)=>({order,applied,plan:p});
 const rank=(c,r)=>c.order.indexOf(Number(r))+1;
 const shape=(m,c,version)=>{
  if(!isObj(m)||Object.keys(m).length>2)return false;
  for(const [slot,seen] of Object.entries(m)){
   if(!idx(slot,2)||!keys(seen,2)||!isObj(seen.rooms)||!isObj(seen.links))return false;
   for(const [room,s] of Object.entries(seen.rooms)){
    if(!idx(room,c.plan.count)||!keys(s,version===1?3:4)||!int(s.revision,0,c.applied)||typeof s.destroyed!=="boolean"||typeof s.marked!=="boolean")return false;
    const r=rank(c,room);
    if(version===1){if(s.destroyed?!(r>0&&r<=s.revision+1):(r>0&&r<=s.revision))return false;}
    else if(!int(s.death_revision,s.revision,c.order.length)||s.destroyed!==(r>0&&r<=s.death_revision))return false;
   }
   for(const [k,g] of Object.entries(seen.links)){
    if(!idx(k,c.plan.links.length)||!int(g,0,c.applied))return false;
    const l=c.plan.links[Number(k)];
    if(Math.max(seen.rooms[l.from]?.revision??-1,seen.rooms[l.to]?.revision??-1)<g)return false;
   }
  }return true
 };
 function migrate(m,c){
  if(c.order.length>c.applied+1||!shape(m,c,1))return null;
  let next=copy(m);
  for(const seen of Object.values(next))for(const [r,s] of Object.entries(seen.rooms))s.death_revision=s.destroyed?Math.max(s.revision,rank(c,r)):s.revision;
  return shape(next,c,2)?next:null
 }
 function observe(m,c,slot,room,links=[]){
  if(!int(slot,0,1)||!int(room,0,c.plan.count-1)||!links.every(k=>int(k,0,c.plan.links.length-1)&&[c.plan.links[k].from,c.plan.links[k].to].includes(room)))return false;
  let seen=m[slot]??={rooms:{},links:{}};
  seen.rooms[room]={revision:c.applied,destroyed:rank(c,room)>0,marked:seen.rooms[room]?.marked??false,death_revision:c.order.length};
  for(let k of links)seen.links[k]=c.applied;return true
 }
 function witness(m,c,slot,room){
  const s=m[slot]?.rooms[room];if(!s||rank(c,room)===0)return false;
  s.destroyed=true;s.revision=c.applied;s.death_revision=c.order.length;return true
 }
 function chart(m,c,slot){
  const s=m[slot]??{rooms:{},links:{}};
  return {rooms:Object.fromEntries(Object.entries(s.rooms).map(([k,v])=>[k,{destroyed:v.destroyed,marked:v.marked,revision:v.revision}])),links:Object.entries(s.links).filter(([k])=>{let l=c.plan.links[k];return !!s.rooms[l.from]&&!!s.rooms[l.to]}).map(([k,g])=>({id:Number(k),reversed:c.plan.links[k].valve&&g%2===1,uncertain:c.plan.links[k].valve&&g<c.applied}))}
 }
 const old=(r,d,marked=false)=>({revision:r,destroyed:d,marked}),v2=(g,d,seen,marked=false)=>({revision:g,destroyed:seen,marked,death_revision:d}),mem=(rooms,links={})=>({0:{rooms,links}});
 let tests=[];function t(n,f){if(!f())throw Error(n);tests.push(n)}
 let c=context([1,3],0);
 t("v1 cannot validate second destruction at same geometry revision",()=>!shape(mem({1:old(0,true),3:old(0,true)}),c,1));
 t("v2 validates both at same geometry revision",()=>shape(mem({1:v2(0,1,true),3:v2(0,2,true)}),c,2));
 t("unobserved second death remains hidden for host",()=>{let m={};observe(m,context(),0,1);observe(m,context(),0,3);witness(m,c,0,1);return shape(m,c,2)&&chart(m,c,0).rooms[3].destroyed===false});
 t("guest and host knowledge independent",()=>{let m={};observe(m,context(),0,1);observe(m,context(),1,3);witness(m,c,0,1);witness(m,c,1,3);return shape(m,c,2)&&!chart(m,c,0).rooms[3]&&!chart(m,c,1).rooms[1]});
 t("witness does not reveal a previously unseen room",()=>{let m={};observe(m,context(),0,1);return !witness(m,c,0,3)&&!chart(m,c,0).rooms[3]});
 t("witness does not expose a link",()=>{let m={};observe(m,context(),0,1);witness(m,c,0,1);return Object.keys(m[0].links).length===0});
 t("marked flag preserved on observe",()=>{let m=mem({1:v2(0,0,false,true)});observe(m,c,0,1);return m[0].rooms[1].marked&&shape(m,c,2)});
 t("hidden endpoint link not rendered",()=>{let m={};observe(m,c,0,1,[0]);return shape(m,c,2)&&chart(m,c,0).links.length===0});
 t("valve remains old until actually observed",()=>{let m={};observe(m,c,0,1,[0]);observe(m,c,0,3);let now=context([1,3],1);let l=chart(m,now,0).links[0];return shape(m,now,2)&&!l.reversed&&l.uncertain});
 t("valve updates on observation",()=>{let m={};observe(m,c,0,1,[0]);observe(m,c,0,3);let now=context([1,3],1);observe(m,now,0,1,[0]);let l=chart(m,now,0).links[0];return shape(m,now,2)&&l.reversed&&!l.uncertain});
 t("stale false observation still valid after contraction",()=>shape(mem({3:v2(0,0,false)}),context([1,3],2),2));
 t("reject false after witnessed death clock",()=>!shape(mem({3:v2(0,2,false)}),c,2));
 t("reject destruction before its death clock",()=>!shape(mem({3:v2(0,1,true)}),c,2));
 t("reject invented destruction of non-heart",()=>!shape(mem({2:v2(0,2,true)}),c,2));
 t("reject future geometry revision",()=>!shape(mem({1:v2(1,2,true)}),c,2));
 t("reject future death revision",()=>!shape(mem({1:v2(0,3,true)}),c,2));
 t("reject death clock behind geometry",()=>!shape(mem({1:v2(1,0,true)}),context([1,3],1),2));
 t("reject invalid link index",()=>!shape(mem({1:v2(0,1,true)},{2:0}),c,2));
 t("reject link not witnessed at either endpoint",()=>!shape(mem({5:v2(0,0,false)},{0:0}),c,2));
 t("reject unknown slot",()=>!shape({2:{rooms:{},links:{}}},c,2));
 t("reject non-canonical room key",()=>!shape(mem({"01":v2(0,0,false)}),c,2));
 t("reject malformed fields",()=>!shape(mem({1:{revision:0,death_revision:1,destroyed:true,marked:"yes"}}),c,2));
 t("v1 no destruction migrates without inventing knowledge",()=>{let a=mem({1:old(0,false,true)},{0:0});let b=migrate(a,context());return b&&eq(chart(a,context(),0),chart(b,context(),0))&&b[0].rooms[1].death_revision===0});
 t("v1 pending destruction retains old marker and geometry",()=>{let x=context([1],0),a=mem({1:old(0,true,true)});let b=migrate(a,x);return b&&eq(chart(a,x,0),chart(b,x,0))&&b[0].rooms[1].death_revision===1});
 t("v1 stale false remains stale",()=>{let x=context([1,3],2),a=mem({1:old(0,false),3:old(1,false)});let b=migrate(a,x);return b&&eq(chart(a,x,0),chart(b,x,0))});
 t("v1 after contraction keeps valve revision",()=>{let x=context([1],1),a=mem({1:old(1,true),3:old(0,false)},{0:1});let b=migrate(a,x);return b&&eq(chart(a,x,0),chart(b,x,0))});
 t("v1 corrupted memory rejected, no repair",()=>migrate(mem({3:old(1,true)}),context([1],1))===null);
 t("v1 impossible two pending rejected",()=>migrate(mem({}),c)===null);
 t("migration does not mutate original",()=>{let a=mem({1:old(0,true)}),before=copy(a);migrate(a,context([1],0));return eq(a,before)});
 t("JSON roundtrip v2 preserves view and validation",()=>{let m=mem({1:v2(0,1,true),3:v2(0,2,true)},{0:0});return shape(copy(m),c,2)&&eq(chart(m,c,0),chart(copy(m),c,0))});
 t("all permutations of three to five hearts",()=>{let count=0;function perm(a){return a.length===0?[[]]:a.flatMap((v,i)=>perm(a.filter((_,k)=>k!==i)).map(p=>[v,...p]))}for(let n=3;n<=5;n++){let p={count:n+2,hearts:Array.from({length:n},(_,i)=>i+1),links:[]};for(let order of perm(p.hearts)){let m={};let empty=context([],0,p);for(let r of order)observe(m,empty,0,r);for(let i=0;i<n;i++){let state=context(order.slice(0,i+1),0,p);witness(m,state,0,order[i]);if(!shape(m,state,2))return false}for(let g=0;g<=n;g++){let state=context(order,g,p);if(!shape(copy(m),state,2))return false}count++}}return count===150});
 return {passed:tests.length,failed:0,permutations:150,tests};
}
console.log(JSON.stringify(runMemoryTests(),null,2));
