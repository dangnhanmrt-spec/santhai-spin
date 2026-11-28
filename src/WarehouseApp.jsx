import React, {useEffect, useState} from 'react';
import {supabaseClient as db} from './supabase';
import Operations from './Operations';
import './operations.css';
import {admin} from './opsShared';


const button={border:'1px solid #ddd',borderRadius:8,padding:'10px 16px',background:'#fff',cursor:'pointer',fontWeight:600};
export default function WarehouseApp(){
 const [role,setRole]=useState(null),[roleLoading,setRoleLoading]=useState(false),[tab,setTab]=useState('warehouse');
 const [user,setUser]=useState(null),[checking,setChecking]=useState(true),[error,setError]=useState(''),[busy,setBusy]=useState(false);
 useEffect(()=>{
  let live=true;let authEventSeen=false;
  const {data:{subscription}}=db.auth.onAuthStateChange((_event,session)=>{
   authEventSeen=true;if(!live)return;setUser(session?.user??null);setChecking(false);
  });
  db.auth.getSession().then(({data,error})=>{if(!live||authEventSeen)return;if(error)setError('Không tải được phiên đăng nhập. Anh thử tải lại trang.');setUser(data.session?.user??null);setChecking(false);}).catch(()=>{if(live){setError('Không kết nối được dịch vụ đăng nhập.');setChecking(false);}});
  return()=>{live=false;subscription.unsubscribe();};
 },[]);
 useEffect(()=>{if(user&&window.location.hash.includes('access_token'))window.history.replaceState(null,'',window.location.pathname);},[user]);
 async function login(){setBusy(true);setError('');try{const {error}=await db.auth.signInWithOAuth({provider:'google',options:{redirectTo:window.location.origin}});if(error)throw error;}catch(e){setError('Chưa đăng nhập được: '+e.message);setBusy(false);}}
 async function logout(){setBusy(true);setError('');try{const {error}=await db.auth.signOut({scope:'local'});if(error)throw error;setUser(null);}catch(e){setError('Chưa đăng xuất được: '+e.message);}finally{setBusy(false);}}
 useEffect(()=>{let live=true;setRole(null);setTab('warehouse');if(!user)return;setRoleLoading(true);admin('context').then(data=>{if(live)setRole(data.role);}).catch(e=>{if(live)setError(e.message);}).finally(()=>{if(live)setRoleLoading(false);});return()=>{live=false;};},[user?.id]);
 const allowed=!!role;
 return <div>
  <header className="app-header"><div className="identity"><span className="brand-mark">ST</span><div><strong>SanThai</strong><small>Quản lý voucher chatbot</small></div></div>{user&&<div className="row"><span className="pill info">{{owner:'Chủ hệ thống',manager:'Quản lý kho',viewer:'Chỉ xem'}[role]||'Đang xác minh'}</span><button disabled={busy} onClick={logout}>Đăng xuất</button></div>}</header>
  <main className="shell">{error&&<p role="alert" className="notice error">{error}</p>}
  {(checking||roleLoading)?<p role="status">Đang kiểm tra đăng nhập…</p>:!user?<section className="panel login"><h1>Quản lý voucher</h1><p className="muted">Theo dõi kho mã và vận hành các đợt phát thưởng.</p><button className="primary" disabled={busy} onClick={login}>{busy?'Đang chuyển đến Google…':'Đăng nhập bằng Google'}</button></section>:allowed?<Operations role={role}/>:<section><h1>Tài khoản chưa có quyền truy cập</h1><p>Anh vui lòng đăng nhập tài khoản quản lý kho mã.</p></section>}
  </main></div>;
}
