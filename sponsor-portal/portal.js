'use strict';
const $=id=>document.getElementById(id);
const make=(tag,value)=>{const el=document.createElement(tag);if(value)el.textContent=value;return el;};
const notice=message=>{$('notice').textContent=message;};
const invitePreview=document.body.dataset.access==='invite-preview';
let token='';
$('account').onclick=()=>{
  if(token){ location.replace('/sponsor-portal/');return; }
  $('login').showModal();
};
$('closeLogin').onclick=()=>$('login').close();
$('adminLink').onclick=()=>{$('moderation').open=true;};
for(const button of document.querySelectorAll('[data-invite-sign-in]')){
  button.addEventListener('click',()=>$('login').showModal());
}
$('auth').onsubmit=async event=>{
  event.preventDefault();
  if(invitePreview)return;
  const form=event.currentTarget;
  const button=event.submitter;
  button.disabled=true;
  try{
    const res=await fetch('/sponsors/session',{method:'POST',redirect:'error',headers:{'Content-Type':'application/json'},body:JSON.stringify(Object.fromEntries(new FormData(form)))});
    const session=await res.json();
    if(!res.ok)throw Error(session.error);
    token=session.token;
    $('adminLink').hidden=$('moderation').hidden=!session.admin;
    $('account').textContent='Sign out';
    $('login').close();
    notice('Signed in to the QA workspace.');
  }catch(e){$('error').textContent=e.message;}
  finally{form.reset();button.disabled=false;}
};
async function request(path,body){
  if(invitePreview)throw Error('Invited accounts are not enabled yet.');
  if(body && !token){$('login').showModal();throw Error('Sign in to continue.');}
  const response=await fetch('/sponsors/'+path,body?{
    method:'POST',redirect:'error',headers:{'Content-Type':'application/json',Authorization:'Bearer '+token},
    body:JSON.stringify(body),
  }:{redirect:'error'});
  const data=await response.json();
  if(!response.ok)throw Error(data.error??'Service unavailable');
  return data;
}
function run(button,action){
  if(button.disabled)return;
  button.disabled=true;
  notice('');
  void Promise.resolve().then(action).catch(error=>notice(error.message)).finally(()=>{button.disabled=false;});
}
function onForm(id,action){
  $(id).addEventListener('submit',event=>{
    event.preventDefault();
    if(invitePreview)return;
    const data=new FormData(event.currentTarget);
    run(event.submitter,()=>action(data));
  });
}
const money=amount=>new Intl.NumberFormat('en-NG',{style:'currency',currency:'NGN',maximumFractionDigits:0}).format(amount);
let sandbox=false;
if(!invitePreview)request('catalog').then(data=>{
  sandbox=data.sandboxCheckout;
  $('reconcile').hidden=!sandbox;
  for(const pkg of data.packages){
    const card=make('article');card.className='package';
    const price=make('p',money(pkg.amount)+(pkg.days===2?' / weekend':' / seven days'));price.className='price';
    const description={mystery:'An emblem on closed vaults in eligible runs.',theme:'A branded banner on the Saga Map.',tournament:'A sponsored event with verified rankings.'};
    const select=make('button','Select placement   →');
    const art=make('div');art.className='art '+pkg.slot;art.setAttribute('aria-hidden','true');
    select.onclick=()=>{$('package').value=pkg.slot;$('booking').scrollIntoView({block:'start'});$('package').focus({preventScroll:true});};
    card.append(art,make('h2',pkg.label),make('p',description[pkg.slot]),price,select);
    $('catalog').append(card);
    const option=make('option',pkg.label);option.value=pkg.slot;$('package').append(option);
  }
  if(!sandbox)$('availability').textContent='Flutterwave sandbox checkout is unavailable. You can still check a reservation or review its status.';
}).catch(()=>notice('The QA sponsorship service is unavailable.'));
const label=state=>String(state).replaceAll('_',' ');
const orderId=()=>$('order').value.trim();
function receipt(result){
  $('order').value=result.id;
  $('receipt').replaceChildren(make('p',money(result.amount)+' · '+label(result.state)),
    make('p','Payment '+result.payment+' · Refund '+result.refund),
    ...(result.reason?[make('p',result.reason)]:[]));
  $('cancel').hidden=result.state!=='reserved';
  $('payment').hidden=!sandbox || result.state!=='reserved';
}
onForm('booking',async data=>{
  const file=data.get('creative');
  if(!(file instanceof File)||file.size<1||file.size>36000)throw Error('Choose a PNG no larger than 36 KB.');
  const bytes=new Uint8Array(await file.arrayBuffer());
  const png=btoa(String.fromCharCode(...bytes));
  const body=Object.fromEntries(data);delete body.creative;
  receipt(await request('reserve',{...body,png,policy:data.get('policy')==='on'}));
  $('orders').scrollIntoView({block:'start'});
  notice('Dates reserved for 30 minutes. Keep your order reference.');
});
onForm('status',async()=>receipt(await request('status',{id:orderId()})));
onForm('payment',async data=>{
  const result=await request('checkout',{id:orderId(),email:data.get('email')});
  const link=new URL(result.link);
  if(link.origin!=='https://checkout.flutterwave.com')throw Error('Unexpected checkout destination.');
  window.location.assign(link.href);
});
onForm('reconcile',async data=>receipt(await request('reconcile',{id:orderId(),transaction:data.get('transaction')})));
$('cancel').onclick=()=>run($('cancel'),async()=>receipt(await request('moderate',{id:orderId(),decision:{action:'cancel'}})));
const query=new URLSearchParams(location.search);
if(!invitePreview && query.has('tx_ref')){
  $('order').value=query.get('tx_ref').slice(0,36);
  $('reconcile').elements.transaction.value=(query.get('transaction_id')??'').slice(0,20);
  history.replaceState(null,'','/sponsor-portal/');
  notice('Checkout returned. Connect your QA account to check verified status.');
}
let cursor=null;
async function queue(after){
  const data=await request('admin-list',{state:$('queue').value,after});
  cursor=data.next;
  $('nextQueue').hidden=!cursor;
  $('review').replaceChildren();
  if(!data.orders.length)$('review').append(make('p','No submissions in this queue.'));
  for(const order of data.orders){
    const card=make('article');card.className='review-card';
    card.append(make('h3',order.business),make('p',order.message),
      make('p',[label(order.slot),label(order.state),order.category,money(order.amount)].join(' · ')),
      make('p',new Date(order.start).toISOString().slice(0,10)+' to '+new Date(order.end).toISOString().slice(0,10)+' UTC'),
      make('p','Payment '+order.payment+' · Refund '+order.refund),
      make('p',order.url?'Submitted destination '+order.url:'No destination'));
    const preview=make('button','Preview creative');
    preview.onclick=()=>run(preview,async()=>{
      const asset=await request('admin-asset',{id:order.id});
      const image=make('img');image.alt='Submitted creative';image.src='data:image/png;base64,'+asset.png;
      const old=card.querySelector('img');if(old)old.remove();
      preview.after(image);
    });
    card.append(preview);
    const reviewed=make('input');reviewed.type='checkbox';
    const labelText=make('label','');labelText.className='check';labelText.append(reviewed,' Confirm family-safe content and destination review');
    const reason=make('textarea');reason.maxLength=160;reason.setAttribute('aria-label','Moderation reason');
    const actions=order.state==='pending_review'?['approve','reject']:['active','scheduled'].includes(order.state)?['suspend']:[];
    if(order.refund==='required'&&['rejected','cancelled','suspended'].includes(order.state))actions.push('confirmRefund');
    if(actions.length)card.append(labelText,reason);
    for(const action of actions){
      const b=make('button',action==='confirmRefund'?'Record externally verified refund':action[0].toUpperCase()+action.slice(1));
      b.onclick=()=>run(b,async()=>{
        await request('moderate',{id:order.id,decision:{action,policyReviewed:reviewed.checked,reason:reason.value}});
        await queue(null);notice('Moderation decision saved.');
      });
      card.append(b);
    }
    const reporting=make('button','View aggregates');
    reporting.onclick=()=>run(reporting,async()=>{
      const r=await request('report',{id:order.id});
      notice(r.impression+' daily unique impressions · '+r.click+' daily unique clicks');
    });
    card.append(reporting);
    if(order.slot==='tournament' && ['active','scheduled'].includes(order.state)){
      const schedule=make('button','Schedule Vault Cup');
      schedule.onclick=()=>run(schedule,async()=>{
        const result=await fetch('/contests/schedule',{method:'POST',redirect:'error',
          headers:{'Content-Type':'application/json',Authorization:'Bearer '+token},body:JSON.stringify({id:order.id})});
        if(!result.ok)throw Error('Unable to schedule the tournament.');
        notice('Vault Cup scheduled.');
      });
      card.append(schedule);
    }
    const audit=make('details');audit.append(make('summary','Audit history'));
    for(const row of order.audit)audit.append(make('p',row.action+' · '+new Date(row.at).toISOString()+(row.reason?' · '+row.reason:'')));
    card.append(audit);$('review').append(card);
  }
}
$('loadQueue').onclick=()=>run($('loadQueue'),()=>queue(null));
$('nextQueue').onclick=()=>run($('nextQueue'),()=>queue(cursor));
for(const id of ['enable','disable']){
  $(id).onclick=()=>run($(id),async()=>{await request('switch',{enabled:id==='enable'});notice(id==='enable'?'QA delivery enabled.':'All placements disabled.');});
}
