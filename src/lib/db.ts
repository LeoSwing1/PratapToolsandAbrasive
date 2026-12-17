import 'server-only';
import { createClient } from '@supabase/supabase-js';
import { createServerClient, type CookieOptions } from '@supabase/ssr';
import { cookies } from 'next/headers';
import { withDeadline, deadlineMs } from './request-deadline';
export function authConfigured(){const url=process.env.NEXT_PUBLIC_SUPABASE_URL?.trim();const key=(process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY?.trim()||process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY?.trim());try{return !!url&&!!key&&["https:","http:"].includes(new URL(url).protocol)}catch{return false}}
function serverKey(){return process.env.SUPABASE_SERVICE_ROLE_KEY?.trim()||process.env.SUPABASE_SECRET_KEY?.trim()}
export function databaseConfigured(){return authConfigured()&&!!serverKey()}
export function db(){ const url=process.env.NEXT_PUBLIC_SUPABASE_URL?.trim(), key=serverKey(); if(!url||!key) throw new Error('Database not configured'); return createClient(url,key,{auth:{persistSession:false,autoRefreshToken:false},global:{fetch:withDeadline(fetch,deadlineMs())}}); }
export async function session(){ if(!authConfigured())throw new Error("Authentication service not configured");const jar=await cookies(); return createServerClient(process.env.NEXT_PUBLIC_SUPABASE_URL!.trim(),(process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY?.trim()||process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY?.trim())!,{global:{fetch:withDeadline(fetch,deadlineMs())},cookies:{getAll:()=>jar.getAll(),setAll:(items: {name:string;value:string;options:CookieOptions}[])=>{try{items.forEach(({name,value,options})=>jar.set(name,value,options))}catch{}}}}); }
export async function admin(){if(!databaseConfigured())return false;try{const auth=await session();const {data:{user}}=await auth.auth.getUser();if(!user?.email_confirmed_at)return false;return await hasOwnerAccess(user.id);}catch{return false}}

// Only call with a user ID returned by verified Supabase authentication.
export async function hasOwnerAccess(userId:string){const {data,error}=await db().from('admins').select('user_id').eq('user_id',userId).maybeSingle();if(error)throw Error('Owner permissions unavailable');return !!data;}
