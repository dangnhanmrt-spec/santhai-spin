import test from 'node:test';
import assert from 'node:assert/strict';
import {allocation} from '../src/voucherAllocation.js';
test('500 eligible codes at 80% produce 400 main and 100 backup',()=>assert.deepEqual(allocation(500,'percent','80'),{main:400,backup:100}));
test('rounding conserves every code including zero and one',()=>{for(let total=0;total<1000;total++)for(const pct of [0,10,33.3,80,100]){const s=allocation(total,'percent',pct);assert.equal(s.main+s.backup,total);assert.ok(Number.isInteger(s.main)&&Number.isInteger(s.backup));}});
test('quantity mode rejects blanks, negative, decimals and too many',()=>{for(const value of ['',-1,2.5,501,'oops'])assert.equal(allocation(500,'count',value),null);assert.deepEqual(allocation(500,'count',400),{main:400,backup:100});});
test('percentage mode rejects bad boundaries',()=>{for(const value of ['',-1,100.1,'oops',Infinity])assert.equal(allocation(500,'percent',value),null);});
