// QA-ORG-01 — modèle exécutable indépendant du moteur, Node.js >= 18.
// Ne modifie pas le jeu. Base réelle: 65af50cd39bbfa7eb84ba76ce1b2337c43075ccc.
// Contrat candidat : destruction et révision géométrique sont deux chronologies distinctes.
const clone = x => JSON.parse(JSON.stringify(x));
const same = (a,b) => JSON.stringify(a)===JSON.stringify(b);
const assert = (x,m) => {if(!x)throw Error(m)};
const heartIds = [1,3,5];
function begin(){return {order:[],applied:[],queue:[],valve:0,version:2}}
function oldAnnounce(s,room){if(s.pending!==-1||s.destroyed.includes(room))return false;s.pending=room;s.destroyed.push(room);return true}
function announce(s,room){
  if(!heartIds.includes(room)||s.order.includes(room))return false;
  s.order.push(room);s.queue.push(room);return true;
}
function invariant(s){
  if(s.version!==2||!Array.isArray(s.order)||!Array.isArray(s.applied)||!Array.isArray(s.queue))return false;
  const appliedRooms=s.applied.map(x=>x.room);
  return s.order.length<=heartIds.length && s.order.every(x=>Number.isInteger(x)&&heartIds.includes(x)) &&
    new Set(s.order).size===s.order.length && same([...appliedRooms,...s.queue],s.order) &&
    s.applied.every(x=>Number.isInteger(x.variant)&&[0,1,2,3].includes(x.variant)) &&
    s.valve===s.applied.length%2;
}
function load(s){return invariant(s)?clone(s):null}
function stage(s,safe){
  if(!s.queue.length||!safe)return null;
  const before=clone(s),next=clone(s),room=next.queue.shift();
  next.applied.push({room,variant:1});next.valve^=1;
  return {before,next};
}
// Transaction candidate, no mutation before confirmation. Refuse stale receipt.
function commit(s,tx,sceneAccepted,writeAccepted){
  if(!tx||!sceneAccepted||!writeAccepted||!same(s,tx.before)||!invariant(tx.next))return false;
  Object.assign(s,clone(tx.next));return true;
}
function lastDestroyed(s){return s.order.length===heartIds.length?s.order.at(-1):-1}
function finalReady(s){return lastDestroyed(s)!==-1&&s.queue.length===0}
function migrateV1(old){
  if(!Array.isArray(old.applied)||!Number.isInteger(old.pending))return null;
  const s=begin();s.applied=clone(old.applied);s.queue=old.pending===-1?[]:[old.pending];
  s.order=[...s.applied.map(x=>x.room),...s.queue];s.valve=old.valve;
  return load(s);
}
function run(){
  const cases=[];function test(name,fn){fn();cases.push(name)}
  test("old model drops second distinct death",()=>{const s={pending:-1,destroyed:[]};assert(oldAnnounce(s,1)&&!oldAnnounce(s,3)&&same(s.destroyed,[1]),"old repro")});
  test("two deaths, both saved before contractions",()=>{const s=begin();announce(s,1);announce(s,3);assert(same(load(s).queue,[1,3]),"two hearts")});
  test("duplicate death does not add a receipt",()=>{const s=begin();announce(s,1);assert(!announce(s,1)&&s.queue.length===1,"dedup")});
  test("unknown room rejected",()=>{const s=begin();assert(!announce(s,2)&&invariant(s),"unknown")});
  test("unsafe move preserves state",()=>{const s=begin();announce(s,1);const b=clone(s);assert(!stage(s,false)&&same(s,b),"unsafe")});
  test("guest refuses scene, no mutation",()=>{const s=begin();announce(s,1);announce(s,3);const b=clone(s);assert(!commit(s,stage(s,true),false,true)&&same(s,b),"scene")});
  test("disk failure preserves both pending",()=>{const s=begin();announce(s,1);announce(s,3);const b=clone(s);assert(!commit(s,stage(s,true),true,false)&&same(s,b),"disk")});
  test("stale receipt rejected after second death",()=>{const s=begin();announce(s,1);const tx=stage(s,true);announce(s,3);assert(!commit(s,tx,true,true)&&same(s.queue,[1,3]),"stale")});
  test("first contraction commits exactly once; second stays queued",()=>{const s=begin();announce(s,1);announce(s,3);let tx=stage(s,true);assert(commit(s,tx,true,true)&&!commit(s,tx,true,true)&&same(s.queue,[3])&&s.valve===1,"commit")});
  test("resume between contractions preserves FIFO and valve parity",()=>{let s=begin();announce(s,1);announce(s,3);commit(s,stage(s,true),true,true);s=load(s);assert(commit(s,stage(s,true),true,true)&&s.valve===0&&same(s.applied.map(x=>x.room),[1,3]),"resume")});
  test("dominant final heart follows destruction order",()=>{const s=begin();[3,5,1].forEach(x=>announce(s,x));assert(lastDestroyed(s)===1&&!finalReady(s),"dominant");while(s.queue.length)assert(commit(s,stage(s,true),true,true),"apply");assert(lastDestroyed(s)===1&&finalReady(s),"final")});
  test("v1 migration with pending preserves history",()=>{const s=migrateV1({applied:[{room:1,variant:1}],pending:3,valve:1});assert(s&&same(s.order,[1,3])&&same(s.queue,[3]),"migration")});
  test("v1 migration with no pending",()=>{const s=migrateV1({applied:[],pending:-1,valve:0});assert(s&&s.queue.length===0,"migration empty")});
  test("corrupt duplicate rejected",()=>{let s=begin();announce(s,1);s.order.push(1);s.queue.push(1);assert(load(s)===null,"duplicate")});
  test("queue omission rejected",()=>{let s=begin();announce(s,1);announce(s,3);s.queue.pop();assert(load(s)===null,"omission")});
  test("queue reorder rejected",()=>{let s=begin();announce(s,1);announce(s,3);s.queue.reverse();assert(load(s)===null,"order")});
  test("bad valve parity rejected",()=>{let s=begin();announce(s,1);s.valve=1;assert(load(s)===null,"parity")});
  test("all six destruction orders with roundtrip between each commit",()=>{let orders=[[1,3,5],[1,5,3],[3,1,5],[3,5,1],[5,1,3],[5,3,1]];for(let order of orders){let s=begin();order.forEach(x=>announce(s,x));s=load(s);while(s.queue.length){assert(commit(s,stage(s,true),true,true),"permutation");s=load(s)}assert(same(s.applied.map(x=>x.room),order)&&lastDestroyed(s)===order.at(-1)&&s.valve===1,"permutation result")}});
  return cases;
}
const results=run();
console.log(JSON.stringify({passed:results.length,failed:0,results},null,2));
