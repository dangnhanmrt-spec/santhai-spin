import React,{useEffect,useRef} from 'react';
import {supabaseClient as db} from './supabase';
export const names={TP10k:'Free topping',x2TP:'x2 topping',M2T1:'Mua 2 tặng 1',Upsiz:'Free upsize','15%':'Giảm 15%'};
export const statusNames={available:'Chưa cấp',issued:'Đã cấp mã',redeemed:'Đã sử dụng',void:'Đã hủy'};
export const date=v=>v?new Date(v).toLocaleString('vi-VN',{timeZone:'Asia/Ho_Chi_Minh',hour:'2-digit',minute:'2-digit',day:'2-digit',month:'2-digit',year:'numeric',hourCycle:'h23'}):'Chưa đặt';
export const vnInput=v=>v?new Date(new Date(v).getTime()+7*3600000).toISOString().slice(0,16):'';
export async function rpc(name,args){const r=await db.rpc(name,args);if(r.error)throw r.error;return r.data;}
export const admin=(action,data={})=>rpc('chatbot_admin',{p_action:action,p_data:data});
export function Modal({title,children,onClose,wide=false,busy=false}){const ref=useRef(null);const back=useRef(null);useEffect(()=>{back.current=document.activeElement;ref.current.showModal();return()=>{ref.current?.close();back.current?.focus?.();};},[]);return <dialog ref={ref} className={`dialog ${wide?'wide':''}`} onCancel={e=>{e.preventDefault();if(!busy)onClose();}}><header className="dialog-head"><h2>{title}</h2><button type="button" aria-label="Đóng cửa sổ" disabled={busy} onClick={onClose}>×</button></header>{children}</dialog>;}

export function DateTime24({value,onChange,disabled=false,required=false,label='Ngày giờ kết thúc'}){
 const [day,time='00:00']=(value||'').split('T');const [hour='00',minute='00']=time.split(':');
 const setTime=(h,m)=>onChange(`${day}T${h}:${m}`);
 return <span style={{display:'flex',gap:8,alignItems:'center',flexWrap:'wrap'}}>
 <input aria-label={`${label} · Ngày`} type="date" required={required} disabled={disabled} value={day} onChange={e=>onChange(e.target.value?`${e.target.value}T${hour}:${minute}`:'')} style={{flex:'1 1 150px',width:'auto'}}/>
 <select aria-label={`${label} · Giờ (00–23)`} disabled={disabled||!day} value={hour} onChange={e=>setTime(e.target.value,minute)} style={{width:80}}>{Array.from({length:24},(_,i)=>String(i).padStart(2,'0')).map(h=><option key={h}>{h}</option>)}</select>
 <span aria-hidden="true">:</span>
 <select aria-label={`${label} · Phút`} disabled={disabled||!day} value={minute} onChange={e=>setTime(hour,e.target.value)} style={{width:80}}>{Array.from({length:60},(_,i)=>String(i).padStart(2,'0')).map(m=><option key={m}>{m}</option>)}</select>
 </span>;
}
