export type Ownership={customer_user_id:string|null;checkout_cart_id:string|null};
export function canReadOrder(order:Ownership,userId:string|null,cartId:string|null){
 if(order.customer_user_id!==null)return !!userId&&order.customer_user_id===userId;
 return !!cartId&&order.checkout_cart_id===cartId;
}
