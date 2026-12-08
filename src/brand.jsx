import React from 'react';

// โลโก้ของระบบ: ภาพอาคาร + โซลาร์รูฟท็อป ตัดจากรูปที่ใช้เป็นแบรนด์ (public/brand/logo-mark.png)
export function BrandMark({size=43,className=''}){
  return <span className={`brand-mark logo ${className}`} style={{width:size,height:size}}>
    <img src="/brand/logo-mark.png" alt="BLUECHIPS MICROHOUSE" width={size} height={size} draggable="false"/>
  </span>;
}

// แบนเนอร์ภาพอาคารสำหรับหน้าเข้าสู่ระบบ
export function BrandBanner(){
  return <div className="brand-banner"><img src="/brand/banner.jpg" alt="อาคาร BLUECHIPS MICROHOUSE พร้อมโซลาร์รูฟท็อป" draggable="false"/><div className="brand-banner-shade"/></div>;
}
