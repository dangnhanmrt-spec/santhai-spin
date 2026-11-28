import React,{useEffect,useRef} from 'react';
import {supabaseClient as db} from './supabase';
export const names={TP10k:'Free topping',x2TP:'x2 topping',M2T1:'Mua 2 tặng 1',Upsiz:'Free upsize','15%':'Giảm 15%'};
export const statusNames={available:'Chưa cấp',issued:'Đã cấp mã',redeemed:'Đã sử dụng',void:'Đã hủy'};
export const date=v=>v?new Date(v).toLocaleString('vi-VN',{timeZone:'Asia/Ho_Chi_Minh',hour:'2-digit',minute:'2-digit',day:'2-digit',month:'2-digit',year:'numeric'}):'Chưa đặt';
export const vnInput=v=>v?new Date(new Date(v).getTime()+7*3600000).toISOString().slice(0,16):'';
export async function rpc(name,args){const r=await db.rpc(name,args);if(r.error)throw r.error;return r.data;}
export const admin=(action,data={})=>rpc('chatbot_admin',{p_action:action,p_data:data});
export function Modal({title,children,onClose,wide=false,busy=false}){const ref=useRef(null);const back=useRef(null);useEffect(()=>{back.current=document.activeElement;ref.current.showModal();return()=>{ref.current?.close();back.current?.focus?.();};},[]);return <dialog ref={ref} className={`dialog ${wide?'wide':''}`} onCancel={e=>{e.preventDefault();if(!busy)onClose();}}><header className="dialog-head"><h2>{title}</h2><button type="button" aria-label="Đóng cửa sổ" disabled={busy} onClick={onClose}>×</button></header>{children}</dialog>;}
