import React,{useEffect,useState} from 'react';
import ManualIssue from './ManualIssue';
import {rpc,date,names,statusNames} from './opsShared';

export default function VoucherHistory({roundId,canExport,canIssue=false,onChanged,manualOnly=false,prizeOnly='',initialStorage='all',revision=0,compact=false}){
 const [manual,setManual]=useState(null);
 const [view,setView]=useState('unissued'),[prize,setPrize]=useState(prizeOnly),[storage,setStorage]=useState(initialStorage),[source,setSource]=useState(manualOnly?'current':'all'),[batch,setBatch]=useState(''),[query,setQuery]=useState('');
 const [page,setPage]=useState(0),[rows,setRows]=useState([]),[total,setTotal]=useState(0),[batches,setBatches]=useState([]),[loading,setLoading]=useState(true),[busy,setBusy]=useState(false),[error,setError]=useState(''),[message,setMessage]=useState(''),[fallback,setFallback]=useState('');
 const [selected,setSelected]=useState(new Set()),[all,setAll]=useState(false),[excluded,setExcluded]=useState(new Set()),[refresh,setRefresh]=useState(0),[search,setSearch]=useState('');
 useEffect(()=>{const t=setTimeout(()=>setSearch(query.trim()),300);return()=>clearTimeout(t);},[query]);
 const filterKey=JSON.stringify({roundId,view,prize,storage,source,batch,search,revision,refresh});
 useEffect(()=>{setPage(0);setSelected(new Set());setAll(false);setExcluded(new Set());setMessage('');setFallback('');},[filterKey]);
 useEffect(()=>{let live=true;rpc('chatbot_history',{p_round_id:roundId,p_filters:{mode:'batches',prize:prizeOnly}}).then(d=>{if(live)setBatches(d);}).catch(e=>{if(live)setError(e.message);});return()=>{live=false;};},[roundId,prizeOnly,revision,refresh]);
 useEffect(()=>{
  let live=true;setRows([]);setLoading(true);setError('');
  rpc('chatbot_history',{p_round_id:roundId,p_filters:{group:view==='batches'?'unissued':view,prize,storage,source,batch,query:search,offset:page*100,limit:100}})
   .then(d=>{if(live){setRows(d.rows);setTotal(d.total);}}).catch(e=>{if(live){setError(e.message);setTotal(0);}}).finally(()=>{if(live)setLoading(false);});
  return()=>{live=false;};
 },[filterKey,page]);
 function openBatch(id){setView('unissued');setBatch(id);setSource('cleared');setStorage('all');setPrize(prizeOnly);setQuery('');}
 function toggle(id){setAll(false);setSelected(s=>{const next=new Set(s);next.has(id)?next.delete(id):next.add(id);return next;});}
 async function exportCodes(download=false){
  setBusy(true);setError('');setMessage('');setFallback('');
  try{
   const collected=[];
   for(let offset=0;;offset+=1000){
    const d=await rpc('chatbot_history',{p_round_id:roundId,p_filters:{mode:'export',group:view,prize,storage,source,batch,query:search,offset,limit:1000,...(!all?{row_ids:[...selected]}:{exclude_ids:[...excluded]})}});
    collected.push(...d.rows.map(r=>r.code));if(d.rows.length<1000)break;
   }
   const codes=[...new Set(collected)],text=codes.join('\n');
   if(!codes.length)throw new Error('Không còn mã trong phạm vi đã chọn. Hãy tải lại danh sách.');
   if(download){const u=URL.createObjectURL(new Blob(['\uFEFFcode\n'+text],{type:'text/csv;charset=utf-8'}));const a=document.createElement('a');a.href=u;a.download=`voucher-${view}-${prize||'tat-ca'}.csv`;a.click();setTimeout(()=>URL.revokeObjectURL(u),1000);setMessage(`Đã tải ${codes.length} mã khác nhau.`);}
   else{try{await navigator.clipboard.writeText(text);setMessage(`Đã copy ${codes.length} mã khác nhau, mỗi mã một dòng.`);}catch{setFallback(text);setMessage('Trình duyệt chưa cho copy tự động. Bấm vào ô bên dưới, Ctrl+A rồi Ctrl+C.');}}
  }catch(e){setError(e.message);}finally{setBusy(false);}
 }
 const selectedCount=all?total-excluded.size:selected.size;
 const searching=query.trim()!==search;
 const batchInfo=batches.find(b=>b.id===batch);
 return <section className={compact?'history-content':'panel history-content'}>
  {!compact&&<div className="toolbar"><div><h2>{manualOnly?'Phát mã thủ công':'Lịch sử mã'}</h2><p>{manualOnly?'Chọn giải và kho → tick mã → xác nhận cấp → copy gửi khách.':'Xem đợt cũ bằng bộ chọn “Đợt đang xem” phía trên.'}</p></div><button disabled={busy||loading} onClick={()=>setRefresh(v=>v+1)}>Tải lại</button></div>}
  <div className={compact?'':'history-body'}>
   {!manualOnly&&<nav className="tabs" aria-label="Nhóm lịch sử"><button disabled={busy} aria-selected={view==='unissued'} onClick={()=>{setView('unissued');setSource('all');}}>Chưa phát</button><button disabled={busy} aria-selected={view==='issued'} onClick={()=>{setView('issued');setBatch('');setSource('current');}}>Đã phát</button><button disabled={busy} aria-selected={view==='batches'} onClick={()=>setView('batches')}>Các lần dọn ({batches.length})</button></nav>}
   {error&&<p className="notice error" role="alert">{error}</p>}{message&&<p className="notice success" role="status">{message}</p>}
   {manualOnly&&!canIssue&&<p className="notice warn">Đợt đã kết thúc. Chuyển mã tồn sang đợt mới trước khi cấp thủ công.</p>}{view==='batches'?<><div className="table-wrap"><table><thead><tr><th>Thời gian dọn</th><th>Người thực hiện</th><th>Giải / kho</th><th className="num">Số mã</th><th></th></tr></thead><tbody>{batches.filter(b=>!prizeOnly||b.pools.some(p=>p.prize===prizeOnly)).map(b=><tr key={b.id}><td>{date(b.at)}</td><td>{b.email||'Tài khoản đã xóa'}</td><td>{b.pools.filter(p=>!prizeOnly||p.prize===prizeOnly).map(p=><span className="sub" key={p.prize+String(p.backup)}>{names[p.prize]} · {p.backup?'Backup':'Chính'}</span>)}</td><td className="num">{b.quantity}</td><td><button onClick={()=>openBatch(b.id)}>Xem mã</button></td></tr>)}</tbody></table></div>{!batches.length&&<p className="empty">Chưa có lần dọn mã nào trong đợt này.</p>}</>:<>
    <div className="filters history-filters">
     {!prizeOnly&&<label>Giải thưởng<select disabled={busy} value={prize} onChange={e=>setPrize(e.target.value)}><option value="">Tất cả giải</option>{Object.entries(names).map(([key,label])=><option key={key} value={key}>{label}</option>)}</select></label>}
     <label>Kho<select disabled={busy} value={storage} onChange={e=>setStorage(e.target.value)}><option value="all">Chính + Backup</option><option value="main">Kho chính</option><option value="backup">Kho backup</option></select></label>
     {view==='unissued'&&!manualOnly&&<label>Nguồn mã<select disabled={busy} value={source} onChange={e=>{setSource(e.target.value);setBatch('');}}><option value="all">Tồn kho + Đã dọn</option><option value="current">Còn trong kho</option><option value="cleared">Đã dọn</option></select></label>}
     <label>Tìm mã<input type="search" disabled={busy} placeholder="Nhập mã cần tìm" value={query} onChange={e=>setQuery(e.target.value)}/></label>
    </div>
    {batch&&<p className="notice">Lần dọn: {batchInfo?date(batchInfo.at):'Đang tải…'} · {batchInfo?.email}<button className="link" disabled={busy} onClick={()=>setBatch('')}>Bỏ lọc lần dọn</button></p>}
    <div className="row between selection-bar"><span aria-live="polite">{loading?'Đang tải…':`${total.toLocaleString('vi-VN')} bản ghi`}{selectedCount>0?` · Đã chọn ${selectedCount}`:''}</span>{canExport&&<div className="actions"><button disabled={busy||loading||searching||!total} onClick={()=>{setAll(true);setExcluded(new Set());setSelected(new Set());}}>Chọn tất cả {total} kết quả</button>{selectedCount>0&&<button disabled={busy} onClick={()=>{setAll(false);setSelected(new Set());}}>Bỏ chọn</button>}{canIssue&&view==='unissued'&&<button className="primary" disabled={busy||loading||searching||!selectedCount} onClick={()=>setManual({group:view,prize,storage,source,batch,query:search,...(!all?{row_ids:[...selected]}:{exclude_ids:[...excluded]})})}>Cấp thủ công ({selectedCount})</button>}{!manualOnly&&<><button disabled={busy||loading||searching||!selectedCount} onClick={()=>exportCodes()}>{busy?'Đang xử lý…':'Copy mã đã chọn'}</button><button disabled={busy||loading||searching||!selectedCount} onClick={()=>exportCodes(true)}>Tải CSV</button></>}</div>}</div>
    {fallback&&<label>Mã đã chọn<textarea className="mono" rows={5} readOnly value={fallback} onFocus={e=>e.target.select()}/></label>}
    <div className="table-wrap history-table"><table><thead><tr>{canExport&&<th><input aria-label="Chọn trang hiện tại" type="checkbox" disabled={busy||loading||!rows.length} checked={!!rows.length&&(all?rows.every(r=>!excluded.has(r.row_id)):rows.every(r=>selected.has(r.row_id)))} onChange={e=>{setAll(false);setSelected(e.target.checked?new Set(rows.map(r=>r.row_id)):new Set());}}/></th>}<th>Mã voucher</th>{!prizeOnly&&<th>Giải thưởng</th>}<th>Kho</th><th>Trạng thái</th><th>{view==='issued'?'Khách nhận':'Thông tin'}</th><th>{view==='issued'?'Ngày cấp':'Ngày nhập / dọn'}</th></tr></thead><tbody>{rows.map(r=><tr key={r.row_id}>{canExport&&<td><input type="checkbox" aria-label={`Chọn ${r.code}`} disabled={busy} checked={all?!excluded.has(r.row_id):selected.has(r.row_id)} onChange={()=>{if(all){setExcluded(s=>{const n=new Set(s);n.has(r.row_id)?n.delete(r.row_id):n.add(r.row_id);return n;});}else toggle(r.row_id);}}/></td>}<td className="mono"><strong>{r.code}</strong></td>{!prizeOnly&&<td>{names[r.prize_code]}</td>}<td>{r.backup?'Backup':'Chính'}</td><td><span className={`pill ${r.status==='available'?'info':''}`}>{r.status==='cleared'?'Đã dọn':statusNames[r.status]||r.status}</span></td><td>{view==='issued'?r.customer_id||'—':r.source==='cleared'?(r.reused_status?`Đã nhập lại · ${statusNames[r.reused_status]}`:'Đã lưu riêng, không nằm trong tồn kho'):r.status==='available'?'Đang nằm trong kho':'Không dùng để phát'}</td><td>{date(view==='issued'?r.issued_at:r.at)}</td></tr>)}</tbody></table></div>
    {!loading&&!rows.length&&!error&&<p className="empty">Không có mã phù hợp.</p>}
    <div className="pagination"><button disabled={busy||loading||page===0} onClick={()=>setPage(v=>v-1)}>Trước</button><span>Trang {page+1} / {Math.max(1,Math.ceil(total/100))}</span><button disabled={busy||loading||(page+1)*100>=total} onClick={()=>setPage(v=>v+1)}>Sau</button></div>
    <p className="footnote" hidden={manualOnly}>Copy và CSV theo đúng bộ lọc, không giới hạn ở trang đang xem. Mã xuất hiện nhiều lần trong lịch sử chỉ được copy một lần. Mã đã dọn không tính vào tồn; cần kiểm tra hiệu lực trước khi nhập lại.</p>
   </>}
  </div>
 {manual&&<ManualIssue roundId={roundId} filters={manual} onClose={()=>setManual(null)} onDone={()=>{setRefresh(v=>v+1);onChanged?.();}}/>}
 </section>;
}
