import {Forgot} from '../../auth/recovery-forms';
export const dynamic='force-dynamic';
export default async function Page({searchParams}:{searchParams:Promise<{sent?:string}>}){return <Forgot portal="account" notice={(await searchParams).sent}/>}
