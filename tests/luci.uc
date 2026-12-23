let snapshot=readlists();
let args={};
for (let g in groups) args[g]=join('\n',snapshot.entries[g]);
let loaded=compile(args);
print(length(loaded.dns),' ',length(loaded.nft),'\n');
for (let bad in ['bad;id','10.0.0.1/8','::/0','a..test','*.test','-test.me','x.test/44','::/129','10.0.0.0/8\n10.2.0.0/16']){
    let rejected=false;
    try{compile({direct:bad,proxy:'',vpn:''});}catch(e){rejected=true;}
    if (!rejected) die('unexpected accept '+bad);
}
let result=compile({direct:'direct.test',vpn:'vpn.test\n10.0.0.0/8',proxy:'::1\nproxy.test'});
print('VALIDATION_OK\n');
print(status());
