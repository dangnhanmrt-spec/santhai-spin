import React,{useState} from 'react';
import {names,Modal} from './opsShared';
import SplitImport from './SplitImport';
import VoucherHistory from './VoucherHistory';
export default function PoolDetail({pool,pools,mode,canWrite,canExport,onClose,onChanged}){
 const [view,setView]=useState(mode),[busy,setBusy]=useState(false),[revision,setRevision]=useState(0);
 const mainPool=pool.backup_for?pools.find(p=>p.id===pool.backup_for):pool;
 function changed(){setRevision(v=>v+1);onChanged();}
 return <Modal title={names[pool.prize_code]} wide onClose={onClose} busy={busy}><div className="dialog-body">
  <nav className="tabs" aria-label="Thao tác giải thưởng"><button disabled={busy} aria-selected={view==='list'} onClick={()=>setView('list')}>Danh sách mã</button>{canWrite&&<button disabled={busy} aria-selected={view==='import'} onClick={()=>setView('import')}>Nhập & phân bổ</button>}</nav>
  <div hidden={view!=='import'}>{canWrite&&mainPool&&<SplitImport mainPool={mainPool} onChanged={changed} onBusy={setBusy}/>}</div>
  {view==='list'&&<VoucherHistory compact roundId={pool.round_id} prizeOnly={pool.prize_code} initialStorage={pool.backup_for?'backup':'main'} canExport={canExport} canIssue={canWrite} onChanged={changed} revision={revision}/>}
 </div><footer className="dialog-foot"><button disabled={busy} onClick={onClose}>Đóng</button></footer></Modal>;
}
