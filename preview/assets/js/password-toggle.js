(function(){'use strict';const eye='<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M2 12s3.5-7 10-7 10 7 10 7-3.5 7-10 7-10-7-10-7Z"/><circle cx="12" cy="12" r="3"/></svg>';const off='<svg viewBox="0 0 24 24" aria-hidden="true"><path d="m3 3 18 18M10.6 10.6a2 2 0 0 0 2.8 2.8M9 5.5a11 11 0 0 1 3-.5c6.5 0 10 7 10 7a15 15 0 0 1-3.2 4.1M6 6.8C3.4 8.7 2 12 2 12s3.5 7 10 7a11 11 0 0 0 4-.8"/></svg>';function init(){document.querySelectorAll('input[type=password]').forEach(input=>{if(input.closest('.pe-password-wrap'))return;const wrap=document.createElement('span');wrap.className='pe-password-wrap';input.before(wrap);wrap.append(input);const b=document.createElement('button');b.type='button';b.className='pe-password-toggle';const set=visible=>{input.type=visible?'text':'password';b.innerHTML=visible?off:eye;b.setAttribute('aria-label',visible?'Ocultar contraseña':'Mostrar contraseña');b.setAttribute('aria-pressed',String(visible));b.title=visible?'Ocultar contraseña':'Mostrar contraseña';};set(false);b.onclick=()=>set(input.type==='password');input.form?.addEventListener('reset',()=>set(false));wrap.append(b);});}if(document.readyState==='loading')document.addEventListener('DOMContentLoaded',init);else init();})();
(function(){'use strict';
const rules=[['Una letra mayúscula',p=>/[A-Z]/.test(p)],['Una letra minúscula',p=>/[a-z]/.test(p)],['Un número',p=>/[0-9]/.test(p)],['Un carácter especial (ej. !@#$%)',p=>/[^a-zA-Z0-9\s]/.test(p)],['8 caracteres o más',p=>p.length>=8]];
window.PEPasswordPolicy={valid:p=>rules.every(r=>r[1](p))};
function initPolicy(){
const form=document.querySelector('#register-form')|| (document.querySelector('#sign-up')?document.querySelector('#login-form'):null);
if(!form)return;
const input=form.querySelector('input[autocomplete="new-password"],input[name="password"],#password');if(!input)return;
const register=form.id==='register-form',list=document.createElement('ul');list.className='pe-password-rules';list.id='pe-password-rules';list.setAttribute('aria-label','Requisitos de contraseña');list.hidden=!register;
rules.forEach(([label])=>{const li=document.createElement('li');li.textContent=label;list.append(li);});
(input.closest('.pe-password-wrap')||input).after(list);
function refresh(){rules.forEach((r,i)=>{list.children[i].dataset.valid=String(r[1](input.value));});if(register)input.setCustomValidity(window.PEPasswordPolicy.valid(input.value)?'':'Cumple todos los requisitos de contraseña.');}
input.addEventListener('input',refresh);form.addEventListener('reset',()=>{setTimeout(refresh,0);});
if(register){input.setAttribute('aria-describedby',list.id);form.addEventListener('submit',e=>{refresh();if(!window.PEPasswordPolicy.valid(input.value)){e.preventDefault();e.stopImmediatePropagation();input.reportValidity();}},true);}
else document.querySelector('#sign-up').addEventListener('click',e=>{list.hidden=false;input.setAttribute('aria-describedby',list.id);refresh();if(!window.PEPasswordPolicy.valid(input.value)){e.preventDefault();e.stopImmediatePropagation();input.focus();}},true);
refresh();
}
if(document.readyState==='loading')document.addEventListener('DOMContentLoaded',initPolicy);else initPolicy();
})();
