package com.novacraft.novacam;
import android.graphics.*;
import android.media.ExifInterface;
import java.io.*;
import io.flutter.plugin.common.MethodCall;

class Studio {
 static Bitmap decode(byte[] bytes,int orientation,int limit)throws Exception{
  BitmapFactory.Options opt=new BitmapFactory.Options();opt.inJustDecodeBounds=true;
  BitmapFactory.decodeByteArray(bytes,0,bytes.length,opt);
  opt.inSampleSize=1;
  while((long)opt.outHeight*opt.outWidth/opt.inSampleSize/opt.inSampleSize>limit)opt.inSampleSize*=2;
  opt.inJustDecodeBounds=false;opt.inMutable=true;
  Bitmap b=BitmapFactory.decodeByteArray(bytes,0,bytes.length,opt);
  int a=new ExifInterface(new ByteArrayInputStream(bytes)).getAttributeInt("Orientation",1);
  int angle=a==6?90:a==8?270:a==3?180:b.getWidth()>b.getHeight()?orientation:0;
  if(angle==0)return b;
  Matrix m=new Matrix();m.postRotate(angle);
  Bitmap result=Bitmap.createBitmap(b,0,0,b.getWidth(),b.getHeight(),m,true);b.recycle();return result;
 }
 static byte[] encode(Bitmap b,int q){
  ByteArrayOutputStream out=new ByteArrayOutputStream();b.compress(Bitmap.CompressFormat.JPEG,q,out);b.recycle();return out.toByteArray();
 }
 static byte[] preview(byte[] bytes,int angle)throws Exception{return encode(decode(bytes,angle,1500000),88);}
 static float clamp(float a,float min,float max){return Math.min(max,Math.max(a,min));}
 static byte[] process(byte[] bytes,int angle,MethodCall c)throws Exception{
  boolean auto=c.argument("auto"),blur=c.argument("blur");
  if(!auto&&!blur)return bytes;
  int max=Runtime.getRuntime().maxMemory()>300000000?16500000:8500000;
  Bitmap b=decode(bytes,angle,max);
  int w=b.getWidth(),h=b.getHeight();
  if(auto){
   float r=0,g=0,blue=0,n=0;
   for(int y=0;y<h;y+=24)for(int x=0;x<w;x+=24){
    int k=b.getPixel(x,y);
    r+=Color.red(k);g+=Color.green(k);blue+=Color.blue(k);n++;
   }
   float mean=(r+g+blue)/3;
   float lift=clamp((120-mean/n)*.19f,-9,17)-4;
   float R=clamp(mean/(r+1),.94f,1.06f)*1.04f,G=clamp(mean/(g+1),.94f,1.06f)*1.04f,B=clamp(mean/(blue+1),.94f,1.06f)*1.04f;
   ColorMatrix cm=new ColorMatrix(new float[]{R,0,0,0,lift,0,G,0,0,lift,0,0,B,0,lift,0,0,0,1,0});
   ColorMatrix sat=new ColorMatrix();sat.setSaturation(1.07f);cm.postConcat(sat);
   Paint paint=new Paint();paint.setColorFilter(new ColorMatrixColorFilter(cm));
   new Canvas(b).drawBitmap(b,0,0,paint);
  }
  if(blur){
   float cx=((Double)c.argument("x")).floatValue()*w,cy=((Double)c.argument("y")).floatValue()*h;
   float radius=((Double)c.argument("size")).floatValue()*w;
   int factor=Math.max(2,w/95);
   Bitmap small=Bitmap.createScaledBitmap(b,w/factor,h/factor,true);
   Bitmap soft=Bitmap.createScaledBitmap(small,Math.max(2,small.getWidth()/2),Math.max(2,small.getHeight()/2),true);
   Paint paint=new Paint(Paint.FILTER_BITMAP_FLAG);
   Shader image=new BitmapShader(soft,Shader.TileMode.CLAMP,Shader.TileMode.CLAMP);
   Matrix m=new Matrix();m.setScale((float)w/soft.getWidth(),(float)h/soft.getHeight());image.setLocalMatrix(m);
   Shader mask=new RadialGradient(cx,cy,radius,new int[]{0,0,Color.WHITE},new float[]{0,.66f,1},Shader.TileMode.CLAMP);
   paint.setShader(new ComposeShader(image,mask,PorterDuff.Mode.DST_IN));
   new Canvas(b).drawRect(0,0,w,h,paint);soft.recycle();small.recycle();
  }
  return encode(b,96);
 }
}
