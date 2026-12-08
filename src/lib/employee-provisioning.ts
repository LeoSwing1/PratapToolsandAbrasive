import 'server-only';
import {db} from './db';import {adminActor} from './finance-returns';import {employeeInput} from './employee-core';
export async function provisionEmployee(f:FormData){
 const who=await adminActor();const v=employeeInput({name:f.get('name'),email:f.get('email'),department:f.get('department'),password:f.get('password'),confirm:f.get('confirm')});
 if(v.password!==f.get('repeat'))return 'password-mismatch';
 const d=db();
 const existing=await d.rpc('owner_staff_directory',{who});
 if(existing.error||!Array.isArray(existing.data))return 'create-rejected';
 if(existing.data.some((r:{enabled:boolean})=>r.enabled))return 'operations-exists';
 // Owner confirms authority over a company-managed identity. Existing users are never silently reset or elevated.
 const created=await d.auth.admin.createUser({email:v.email,password:v.password,email_confirm:true});
 if(created.error||!created.data.user)return 'create-rejected';
 const uid=created.data.user.id;
 const assigned=await d.rpc('owner_assign_employee',{who,uid,dept:v.department,employee_name:v.name});
 // If assignment fails, retain unprivileged Auth identity for explicit recovery. Never retry creation or delete an uncertain account.
 return assigned.error?'assignment-pending':'created';
}
export async function resetEmployeePassword(f:FormData){
 const who=await adminActor();const uid=String(f.get('uid')??''),password=String(f.get('password')??'');
 if(!/^[0-9a-f-]{36}$/i.test(uid)||password.length<12||new TextEncoder().encode(password).length>72||password!==f.get('repeat')||f.get('confirm')!=='yes')return 'reset-rejected';
 const d=db();const directory=await d.rpc('owner_staff_directory',{who});
 if(directory.error||!Array.isArray(directory.data)||!directory.data.some((r:{user_id:string})=>r.user_id===uid))return 'reset-rejected';
 const owner=await d.from('admins').select('user_id').eq('user_id',uid).maybeSingle();if(owner.error||owner.data)return 'reset-rejected';
 const result=await d.auth.admin.updateUserById(uid,{password});return result.error?'reset-rejected':'password-reset';
}
