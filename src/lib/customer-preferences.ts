import 'server-only';import {session} from './db';import {z} from 'zod';
export async function verifiedCustomer(){try{const {data:{user},error}=await (await session()).auth.getUser();return !error&&user?.email_confirmed_at?user:null}catch{return null}}
export const addressFields=z.object({label:z.string().trim().min(1).max(60),name:z.string().trim().min(2).max(120),mobile:z.string().regex(/^[6-9]\d{9}$/),address:z.string().trim().min(8).max(500),city:z.string().trim().min(2).max(100),state:z.string().trim().min(2).max(100),pincode:z.string().regex(/^[1-9]\d{5}$/)});
