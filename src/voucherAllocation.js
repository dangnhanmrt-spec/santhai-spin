export function allocation(total,mode,value){
 if(value===''||!Number.isFinite(Number(value)))return null;
 const n=Number(value);
 if(!Number.isInteger(total)||total<0||n<0)return null;
 if(mode==='percent'){
  if(n>100)return null;
  const main=Math.floor(total*n/100);
  return {main,backup:total-main};
 }
 if(!Number.isInteger(n)||n>total)return null;
 return {main:n,backup:total-n};
}
