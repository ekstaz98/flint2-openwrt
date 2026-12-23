'use strict';
// Exercise the view's RPC wiring, read-only state and non-destructive refresh.
const assert=require('node:assert/strict');
const fs=require('node:fs');
const viewSource=fs.readFileSync('luci/control.js','utf8');
const build=new Function('view','rpc','ui','poll','E','L',viewSource);
function E(tag,props={},children=[]) {
 return {tag,props,children:[].concat(children),style:{setProperty(){}},
  appendChild(el){this.children.push(el);},replaceChildren(...args){this.children=args;}};
}
function nodes(r,tag){
 return r && r.tag ? [...(r.tag===tag?[r]:[]),...r.children.flatMap(n=>nodes(n,tag))]:[];
}
async function test(write){
 const data={status:{paths:{},history:{}},lists:{revision:'original',entries:{vpn:['site.test'],direct:[],proxy:[]}}};
 for (const k of Object.keys(data.lists.entries))
  data.status.paths[k]={dev:k,up:true,ready:true,running:true,guard:true,rx:10,tx:20,bytes:15,packets:1,drops:0};
 let tick,done,modal;
 const rpc={declare:({method})=>async(...args)=>{
  if(method==='apply') {assert.deepEqual(args,['','site.test\nnew.test','','original']);done=true;return {ok:true};}
  return data[method];
 }};
 const ui={showModal(t,c){modal=E('modal',{},c);},hideModal(){},addNotification(){}};
 const page=build({extend:x=>x},rpc,ui,{add:fn=>{tick=fn;}},E,{hasViewPermission:()=>write});
 const root=page.render(await page.load());
 const inputs=nodes(root,'textarea');
 assert.equal(inputs.length,3);
 assert.equal(inputs[1].readOnly,!write);
 if(!write){ assert.equal(nodes(root,'button').length,0);return; }
 inputs[1].value+='\nnew.test';inputs[1].props.input();
 await tick();
 assert.equal(inputs[1].value,'site.test\nnew.test');
 const submit=nodes(root,'button').find(b=>b.children[0]==='Проверить и применить');
 assert.equal(submit.disabled,false);
 submit.props.click();nodes(modal,'button')[1].props.click();
 await new Promise(resolve=>setImmediate(resolve));
 assert.equal(done,true);
}
test(false).then(()=>test(true)).then(()=>console.log('VIEW-PASS'));
