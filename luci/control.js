'use strict';
'require view';
'require rpc';
'require ui';
'require poll';

const api = (method, params) => rpc.declare({ object: 'flint', method, params: params || [], reject: true });
const statusCall = api('status'), listCall = api('lists');
const controlCall = api('control', ['group','action']);
const saveCall = api('apply', ['direct','vpn','proxy','revision']);
const groups = ['direct','vpn','proxy'];
const names = { direct:'DIRECT', vpn:'VPN', proxy:'PROXY' };
const titles = { direct:'Провайдер', vpn:'AmneziaWG', proxy:'Vina Proxy' };
const errors = {
    BUSY:'Другая операция ещё выполняется.', STALE:'Списки уже изменены. Обновите страницу перед повторным редактированием.',
    OVERLAP:'Есть повтор или пересечение между правилами.', DOMAIN:'Проверьте домены. Используйте ASCII или Punycode без схемы и пути.',
    CIDR:'Некорректная маска подсети.', ALIGN:'Укажите сетевой адрес подсети без битов хоста.',
    SIZE:'Превышен лимит в 512 записей или длина поля.', FORMAT:'Формат списков изменён. Запись отключена.'
};
function bytes(n) {
    let i=0;
    while (n>=1024 && i<4) { n/=1024; i++; }
    return n.toFixed(i ? 1 : 0)+' '+['Б','КиБ','МиБ','ГиБ','ТиБ'][i];
}
function button(label, fn, cls) {
    return E('button', { type:'button', 'class':'btn cbi-button '+(cls||''), click:fn }, label);
}
function box(cls, children) { return E('div',{'class':'ft-'+cls},children); }
function note(s) { return E('p',{'class':'ft-note'},s); }
function fail(e) { ui.addNotification(null,E('p',{},errors[e.message] || 'Не удалось выполнить операцию. Проверьте состояние служб и обновите страницу.'),'error'); }
function confirmAction(title, text, action) {
    ui.showModal(title,[E('p',{},text),box('buttons',[
        button('Отмена',()=>ui.hideModal()),
        button('Подтвердить',()=>{ ui.hideModal(); action(); },'cbi-button-apply')
    ])]);
}
const style = `
#flint{--line:rgba(127,140,154,.35);--muted:rgba(127,140,154,.08);max-width:1300px}
#flint .ft-grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,255px),1fr));gap:14px;margin:14px 0}
#flint .ft-card,#flint .ft-block{padding:18px;border:1px solid var(--line);border-radius:12px;min-width:0}
#flint .ft-card{display:flex;flex-direction:column;gap:12px;border-top:4px solid var(--accent)}
#flint .ft-block{margin:18px 0}
#flint .ft-row,#flint .ft-buttons{display:flex;align-items:center;gap:8px;flex-wrap:wrap}
#flint .ft-row{justify-content:space-between}
#flint .ft-note{font-size:.92em;opacity:.8;line-height:1.55;margin:5px 0}
#flint .ft-label{font-size:.85em;font-weight:700;letter-spacing:.08em}
#flint .ft-value{font-size:1.55em;font-weight:600;line-height:1.3}
#flint .ft-pill{border-radius:20px;padding:4px 10px;background:var(--muted);font-size:.9em}
#flint .ft-warn{background:#ffb33829;padding:8px;border-radius:6px}
#flint .ft-ok{border:1px solid #269479;padding:6px 9px;border-radius:6px}
#flint .ft-buttons{margin-top:auto}
#flint .ft-buttons button{margin:0}
#flint textarea{width:100%;height:230px;resize:vertical;box-sizing:border-box;font:13px/1.6 monospace;white-space:pre;overflow:auto}
#flint .ft-scroll{overflow:auto}
#flint table{width:100%;border-collapse:collapse;white-space:nowrap;margin:10px 0}
#flint td,#flint th{padding:10px;text-align:right;border-bottom:1px solid var(--line)}
#flint td:first-child,#flint th:first-child{text-align:left}
#flint h3{margin:0;padding:0;border:0}
`;
return view.extend({
    load: function(){ return Promise.all([statusCall(),listCall()]); },
    render: function(data) {
        const writable=L.hasViewPermission(), inputs={}, counters={};
        const cards=box('grid'), history=box('scroll'), stamp=box('pill'), editor=box('grid');
        let busy=false, original, revision, previous;
        function card(k,p,rate) {
            const direct=k==='direct';
            let state=direct ? (p.up?'Активен':'Недоступен') :
                p.lock?'Заблокирован':p.ready?'Маршрут включён':p.running?'Ожидание':'Выключен';
            const card=box('card',[
                box('row',[box('label',names[k]),box('pill',state)]),
                E('h3',{},titles[k]),box('value',bytes(p.bytes)),
                note('От клиентов · '+p.packets+' пакетов'),
                note(p.dev+' · '+rate)
            ]);
            card.style.setProperty('--accent',{direct:'#219a85',vpn:'#4386dd',proxy:'#9166d5'}[k]);
            if (direct) {
                card.appendChild(note('Обычный выход для остальных адресов. Защищённые маршруты не переключаются на него при сбое.'));
                return card;
            }
            card.appendChild(box(p.guard?'ok':'warn',p.guard?'Kill Switch включён':'Проверьте защиту fw4'));
            card.appendChild(note('Блокировок в цепочке · '+p.drops));
            if (writable) {
                function act(label,op,text) {
                    return button(label,()=>confirmAction(titles[k]+' · '+label,text,()=>
                        execute(()=>controlCall(k,op))),op==='lock'?'cbi-button-negative':'');
                }
                const btns=[p.running?act('Остановить','stop','Служба остановится до запуска или перезагрузки. Выбранные адреса будут недоступны.'):
                    act('Запустить','start','Запустить службу и дождаться проверки выхода?')];
                if (p.running) btns.push(act('Перезапустить','restart','Активные соединения этого выхода прервутся.'));
                btns.push(p.lock?act('Снять блокировку','unlock','Возобновить доступ только через назначенный выход? Автоматическая защита останется включена.'):
                    act('Заблокировать','lock','Остановить пересылку через этот выход, сохранив службу и защиту? Блокировка сохранится после перезагрузки.'));
                card.appendChild(box('buttons',btns));
            }
            return card;
        }
        function update(s) {
            if (!s.paths) throw new Error('STATUS');
            const now=Date.now();
            const row=cells=>E('tr',{},cells.map(x=>E('td',{},x)));
            const table=E('table',{},[E('thead',{},[E('tr',{},['Интерфейс','Принято','Отправлено','За день','За месяц'].map(t=>E('th',{},t)))])]);
            const body=E('tbody');
            table.appendChild(body);
            cards.replaceChildren(...groups.map(k=>{
                let p=s.paths[k], old=previous && previous.paths[k], rate='—';
                if (old && now>previous.at && p.rx>=old.rx && p.tx>=old.tx)
                    rate='↓ '+bytes((p.rx-old.rx)*1000/(now-previous.at))+'/с  ↑ '+bytes((p.tx-old.tx)*1000/(now-previous.at))+'/с';
                return card(k,p,rate);
            }));
            previous={at:now,paths:s.paths};
            let last=0;
            for (let k of groups) {
                let p=s.paths[k], h=s.history[p.dev]||{};
                last=Math.max(last,h.updated||0);
                const sum=r=>r?bytes(r.rx+r.tx):'—';
                body.appendChild(row([(k==='direct'?'WAN':titles[k])+' · '+p.dev,bytes(p.rx),bytes(p.tx),sum(h.day),sum(h.month)]));
            }
            history.replaceChildren(table,note('Принято и отправлено с запуска интерфейса. День и месяц по vnStat'+(last?' на '+new Date(last*1000).toLocaleString('ru-RU'):'')+'. WAN включает туннели.'));
            stamp.textContent='Обновлено '+new Date().toLocaleTimeString('ru-RU');
        }
        const refresh=async()=>{ if (!busy) { try { const s=await statusCall(); if(!busy) update(s); } catch(e){stamp.textContent='Нет связи с LuCI';} } };
        async function execute(fn) {
            if (busy) return;
            busy=true;
            ui.showModal('Применение настроек',[E('p',{'class':'spinning'},'Проверяю состояние роутера…')]);
            try {
                let res=await fn();
                if (!res.ok) throw new Error(res.error);
                update(await statusCall());
                ui.addNotification(null,E('p',{},'Команда выполнена. Статус обновляется автоматически.'),'info');
            } catch(e) { fail(e); }
            finally { busy=false; ui.hideModal(); }
        }
        const save=button('Проверить и применить',()=>{
            confirmAction('Изменить списки?','Изменения затронут всю сеть. При смене доменов перезапустится DNS. Удалённые из защищённых списков адреса могут пойти напрямую.',()=>execute(async()=>{
                let res=await saveCall(inputs.direct.value,inputs.vpn.value,inputs.proxy.value,revision);
                if (res.ok) fill(await listCall());
                return res;
            }));
        },'cbi-button-apply');
        function dirty(){
            let changed=false;
            for (const k of groups) {
                const v=inputs[k].value;
                counters[k].textContent=String(v.split('\n').filter(x=>x.trim()).length);
                if (v!==original[k]) changed=true;
            }
            save.disabled=!changed;
        }
        function fill(s){
            if (!s.entries) throw new Error('FORMAT');
            revision=s.revision; original={};
            for (const k of groups) inputs[k].value=original[k]=s.entries[k].join('\n');
            dirty();
        }
        for (const k of groups) {
            const id='flint-'+k;
            counters[k]=box('pill','0');
            inputs[k]=E('textarea',{id,spellcheck:'false',wrap:'off',placeholder:'example.org\n192.0.2.0/24',input:dirty});
            inputs[k].readOnly=!writable;
            editor.appendChild(E('div',{},[box('row',[E('label',{for:id},names[k]),counters[k]]),inputs[k]]));
        }
        const section=box('block',[E('h3',{},'Списки сайтов и сетей')]);
        if (data[1].entries) {
            section.appendChild(note('Одна строка — домен с поддоменами, IP или CIDR. При совпадении IP приоритет у PROXY, затем VPN, затем DIRECT. До 512 записей.'));
            section.appendChild(editor);
            fill(data[1]);
            if (writable) section.appendChild(box('buttons',[save,button('Отменить правки',()=>{for(const k of groups) inputs[k].value=original[k]; dirty();})]));
            section.appendChild(note('Используйте DNS роутера. Кэш клиента и ранее полученные IP могут сохранять старый маршрут. Общий IP может затронуть несколько сайтов.'));
        } else section.appendChild(box('warn',errors.FORMAT));
        update(data[0]);
        poll.add(refresh,10);
        return E('div',{id:'flint'},[E('style',{},style),box('row',[E('h2',{},'Flint 2 · Маршрутизация'),stamp]),
            note('Состояние правил и интерфейсов. Доступность конкретного сайта зависит от сервера.'),cards,
            box('block',[E('h3',{},'Статистика трафика'),history]),section]);
    },
    handleSaveApply:null, handleSave:null, handleReset:null
});
