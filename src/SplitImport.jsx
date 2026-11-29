import React,{useEffect,useMemo,useRef,useState} from 'react';
import {rpc} from './opsShared';
import {parseVoucherCodes} from './voucherImport';
import {allocation} from './voucherAllocation';

export default function SplitImport({mainPool,onChanged,onBusy}){
 const [text,setText]=useState(''),[mode,setMode]=useState('percent'),[value,setValue]=useState('80');
 const [preview,setPreview]=useState(null),[checking,setChecking]=useState(false),[busy,setBusy]=useState(false);
 const [error,setError]=useState(''),[message,setMessage]=useState(''),[revision,setRevision]=useState(0),[fileKey,setFileKey]=useState(0);
 const request=useRef(null),generation=useRef(0);
 const parsed=useMemo(()=>{if(!text.trim())return {codes:[],error:''};try{return {codes:parseVoucherCodes(text),error:''};}catch(e){return {codes:[],error:e.message};}},[text]);
 const split=allocation(preview?.eligible||0,mode,value);
 useEffect(()=>{
  let live=true;setPreview(null);setError('');request.current=null;
  if(!parsed.codes.length){setChecking(false);return;}
  setChecking(true);
  const timer=setTimeout(()=>rpc('chatbot_split_import',{p_main_pool_id:mainPool.id,p_codes:parsed.codes}).then(data=>{if(live)setPreview(data);}).catch(e=>{if(live)setError(e.message);}).finally(()=>{if(live)setChecking(false);}),400);
  return()=>{live=false;clearTimeout(timer);};
 },[parsed,mainPool.id,revision]);
 function changeText(next){generation.current++;setText(next);setPreview(null);setMessage('');request.current=null;}
 function changeAllocation(nextMode,nextValue){setMode(nextMode);setValue(nextValue);request.current=null;setMessage('');}
 async function save(){
  if(!preview||!split||!preview.eligible||busy)return;
  setBusy(true);onBusy(true);setError('');setMessage('');
  request.current ||= {p_main_pool_id:mainPool.id,p_codes:parsed.codes,p_main_count:split.main,p_fingerprint:preview.fingerprint,p_request_id:crypto.randomUUID()};
  try{
   const r=await rpc('chatbot_split_import',request.current);
   setMessage(`Đã nhập ${r.inserted} mã: ${r.main} vào kho chính, ${r.backup} vào backup. Bỏ qua ${r.duplicate_input+r.existing} mã trùng.`);
   setText('');setPreview(null);setFileKey(v=>v+1);request.current=null;onChanged();
  }catch(e){setError(`${e.message}. Nếu mất kết nối, bấm Nhập và phân bổ lần nữa để kiểm tra lại cùng yêu cầu.`);}
  finally{setBusy(false);onBusy(false);}
 }
 return <section className="split-import">
  <p className="muted">Dán một lần cho giải này, rồi chia mã giữa kho chính và backup. Mỗi mã chỉ vào một kho.</p>
  {message&&<p className="notice success" role="status">{message}</p>}
  <label>Chọn file CSV/TXT một cột<input key={fileKey} type="file" accept=".csv,.txt" disabled={busy} onChange={async e=>{
   const f=e.target.files?.[0];if(!f)return;const seq=++generation.current;setPreview(null);setChecking(true);
   try{if(f.size>1024*1024)throw new Error('File tối đa 1 MB');const contents=await f.text();if(seq===generation.current)changeText(contents);}
   catch(e){setError(e.message);setChecking(false);}
  }}/></label>
  <label className="import-text">Danh sách mã<textarea rows={5} className="mono" value={text} disabled={busy} onChange={e=>changeText(e.target.value)} placeholder={'Dán mỗi mã một dòng\nABCDE\nF7H9K'}/></label>
  {(parsed.error||error)&&<p className="notice error" role="alert">{parsed.error||error}</p>}
  <div className="import-counts" aria-live="polite">
   <span>Tổng đã nhập <strong>{parsed.codes.length}</strong></span>
   <span>Trùng trong danh sách <strong>{preview?.duplicate_input??'—'}</strong></span>
   <span>Đã có trong hệ thống <strong>{preview?.existing??'—'}</strong></span>
   <span className="ready-count">Có thể nhập <strong>{preview?.eligible??'—'}</strong></span>
  </div>
  <div className="row between allocation-title"><h3>Phân bổ mã mới</h3><label className="check">Chia theo<select aria-label="Cách phân bổ" disabled={busy} value={mode} onChange={e=>changeAllocation(e.target.value,e.target.value==='percent'?'80':String(split?.main||0))}><option value="percent">Tỷ lệ %</option><option value="count">Số lượng</option></select></label></div>
  <div className="allocation-grid">
   <label>Kho chính {mode==='percent'?'(%)':'(số mã)'}<input aria-label={mode==='percent'?'Tỷ lệ kho chính':'Số mã kho chính'} type="number" min="0" max={mode==='percent'?100:preview?.eligible||0} step={mode==='percent'?'0.1':'1'} value={value} disabled={busy} onChange={e=>changeAllocation(mode,e.target.value)}/></label>
   <div className="allocation-result"><span>Kho chính</span><strong>{preview&&split?split.main:'—'} <small>mã</small></strong></div>
   <div className="allocation-result backup"><span>Kho backup {mode==='percent'&&split?`(${Number((100-Number(value)).toFixed(2))}%)`:''}</span><strong>{preview&&split?split.backup:'—'} <small>mã</small></strong></div>
  </div>
  {!split&&<p className="notice warn">{mode==='percent'?'Tỷ lệ phải từ 0 đến 100%.':'Số mã chính phải là số nguyên, không vượt số có thể nhập.'}</p>}
  <p className="footnote">Backup nhận phần còn lại, kể cả mã lẻ. Tỷ lệ này không thay đổi tỷ lệ trúng thưởng trên Botcake.</p>
  <div className="row between"><span role="status" className="muted">{checking?'Đang kiểm tra mã trùng…':preview?.eligible===0?'Không có mã mới để nhập.':''}</span><div className="actions"><button disabled={busy||checking||!parsed.codes.length} onClick={()=>setRevision(v=>v+1)}>Kiểm tra lại</button><button className="primary" disabled={busy||checking||!preview?.eligible||!split} onClick={save}>{busy?'Đang nhập…':'Nhập và phân bổ'}</button></div></div>
 </section>;
}
