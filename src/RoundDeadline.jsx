import React,{useEffect,useState} from 'react';
import {DateTime24} from './opsShared';
import {supabaseClient as db} from './supabase';
const control={padding:'10px 14px',border:'1px solid #d6d3d1',borderRadius:8,background:'#fff'};
export const vietnamInput=v=>v?new Date(new Date(v).getTime()+7*3600000).toISOString().slice(0,16):'';
export default function RoundDeadline({round,onSaved}){
 const [value,setValue]=useState(vietnamInput(round.entry_closes_at)),[busy,setBusy]=useState(false),[error,setError]=useState(''),[saved,setSaved]=useState(false),[confirm,setConfirm]=useState(false);
 useEffect(()=>{setValue(vietnamInput(round.entry_closes_at));},[round.id,round.entry_closes_at]);
 const changed=value!==vietnamInput(round.entry_closes_at);
 async function save(){setBusy(true);setError('');try{const result=await db.rpc('chatbot_set_entry_deadline',{p_round_id:round.id,p_closes_at:value?`${value}:00+07:00`:null});if(result.error)throw result.error;setConfirm(false);setSaved(true);await onSaved();}catch(e){setError(e.message);}finally{setBusy(false);}}
 return <section style={{marginTop:20,padding:16,background:'#fafaf9',borderRadius:8}} aria-label={`Giờ kết thúc ${round.name}`}>
 <h4 style={{margin:'0 0 8px'}}>Ngừng nhận người chơi mới</h4>
 <p style={{margin:'0 0 14px',color:'#57534e'}}>Giờ Việt Nam (UTC+7). Đến giờ này, bot báo vòng quay đã khép lại dù kho còn mã. Khách đã có lượt được cấp voucher thêm 3 phút. Mã tồn vẫn chuyển được sang đợt sau.</p>
 <form onSubmit={e=>{e.preventDefault();setConfirm(true);}} style={{display:'flex',gap:12,alignItems:'center',flexWrap:'wrap'}}>
 <label>Ngày, giờ kết thúc <DateTime24 label={`Ngày giờ kết thúc ${round.name}`} value={value} disabled={busy||round.status==='closed'} onChange={v=>{setValue(v);setSaved(false);}}/></label>
 {round.status!=='closed'&&<button style={{...control,background:'#b66a24',color:'#fff'}} disabled={busy||!changed}>Lưu giờ kết thúc</button>}</form>
 <p style={{fontSize:13,color:'#78716c'}}>{round.entry_closes_at?`Đã lưu: ${new Date(round.entry_closes_at).toLocaleString('vi-VN',{timeZone:'Asia/Ho_Chi_Minh',hourCycle:'h23'})}`:'Chưa đặt giờ kết thúc — hiện chỉ kiểm tra tồn mã.'} Mốc này không thay đổi hạn sử dụng voucher hoặc giờ đóng vòng quay trong Botcake.</p>
 {error&&<p role="alert" style={{color:'#b91c1c'}}>{error}</p>}{saved&&<p role="status" style={{color:'#166534'}}>Đã lưu giờ kết thúc.</p>}
 {confirm&&<div role="dialog" aria-modal="true" aria-label="Xác nhận giờ kết thúc" style={{position:'fixed',inset:0,background:'#0006',display:'grid',placeItems:'center',zIndex:30,padding:20}}><div style={{background:'#fff',borderRadius:12,padding:24,maxWidth:440}}><h3>Xác nhận giờ kết thúc</h3><p>{value?`Ngừng nhận người chơi mới từ ${value.slice(11)} ngày ${value.slice(0,10).split('-').reverse().join('/')} (giờ Việt Nam).`:'Bỏ giới hạn thời gian, chỉ chặn theo tồn kho.'}</p>{value&&new Date(`${value}:00+07:00`)<=new Date()&&<p style={{color:'#b91c1c'}}>Mốc này đã qua. Lưu sẽ chặn người mới ngay.</p>}<div style={{display:'flex',gap:12}}><button style={control} disabled={busy} onClick={()=>setConfirm(false)}>Hủy</button><button style={control} disabled={busy} onClick={save}>{busy?'Đang lưu…':'Xác nhận lưu'}</button></div></div></div>}
 </section>;
}
