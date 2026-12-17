import BrandLoader from './brand-loader';
import {SkeletonLoader} from './mobile-ui';
export default function Loading(){return <main className="pt-loading" aria-busy="true" aria-label="Loading store"><BrandLoader label="Loading store" overlay/><div className="pt-skeleton pt-skeleton-hero"/><div className="pt-grid">{Array.from({length:8},(_,i)=><SkeletonLoader key={i}/>)}</div></main>}
