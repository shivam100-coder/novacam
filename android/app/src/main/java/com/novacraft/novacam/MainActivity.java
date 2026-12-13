package com.novacraft.novacam;

import android.hardware.Camera;
import android.media.*;
import android.graphics.*;
import android.os.*;
import android.provider.MediaStore;
import android.content.*;
import android.net.Uri;
import java.io.*;
import java.util.*;
import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.*;
import io.flutter.view.TextureRegistry;

@SuppressWarnings("deprecation")
public class MainActivity extends FlutterActivity {
 Camera cam;
 TextureRegistry.SurfaceTextureEntry entry;
 MediaRecorder rec;
 File movie;
 int id,rotation;
 boolean front,video;
 MethodChannel.Result permission;
 Uri last;
 byte[] jpeg;
 static final String CAMERA="android.permission.CAMERA", MIC="android.permission.RECORD_AUDIO";
 @Override public void configureFlutterEngine(FlutterEngine engine){
  new MethodChannel(engine.getDartExecutor().getBinaryMessenger(),"nova").setMethodCallHandler((c,r)->{
   try{
    switch(c.method){
     case "permit":
      String perm=Boolean.TRUE.equals(c.arguments)?MIC:CAMERA;
      if(checkSelfPermission(perm)==0){r.success(true);return;}
      if(permission!=null){r.success(false);return;}
      permission=r;requestPermissions(new String[]{perm},71);return;
     case "settings":startActivity(new Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS,Uri.parse("package:"+getPackageName())));break;
     case "open":
      close();front=c.argument("front");video=c.argument("video");
      Camera.CameraInfo info=new Camera.CameraInfo();
      for(id=0;id<Camera.getNumberOfCameras();id++){
       Camera.getCameraInfo(id,info);
       if(info.facing==(front?1:0))break;
      }
      if(id==Camera.getNumberOfCameras())throw new Exception("Lens unavailable. Switch cameras.");
      rotation=info.orientation;
      cam=Camera.open(id);
      entry=engine.getRenderer().createSurfaceTexture();
      Camera.Parameters p=cam.getParameters();
      Camera.Size best=null;
      for(Camera.Size s:p.getSupportedPictureSizes())
       if(best==null || (s.width*s.height<=16000000 && (best.width*best.height>16000000||s.width*s.height>best.width*best.height)))best=s;
      p.setPictureSize(best.width,best.height);p.setJpegQuality(97);p.setRotation(rotation);
      double target=video?16./9:(double)best.width/best.height,score=9999;
      Camera.Size preview=null;
      for(Camera.Size s:p.getSupportedPreviewSizes()){
       double cost=Math.abs((double)s.width/s.height-target)*5000+Math.abs(s.width-1280)*0.1;
       if(cost<score){preview=s;score=cost;}
      }
      p.setPreviewSize(preview.width,preview.height);
      p.setRecordingHint(video);
      if(p.getSupportedWhiteBalance()!=null&&p.getSupportedWhiteBalance().contains("auto"))p.setWhiteBalance("auto");
      if(video&&p.isVideoStabilizationSupported())p.setVideoStabilization(true);
      String focus=video?"continuous-video":"continuous-picture";
      if(p.getSupportedFocusModes().contains(focus))p.setFocusMode(focus);
      cam.setParameters(p);
      cam.setDisplayOrientation(front?(360-rotation)%360:rotation);
      entry.surfaceTexture().setDefaultBufferSize(preview.width,preview.height);
      cam.setPreviewTexture(entry.surfaceTexture());cam.startPreview();
      r.success(Arrays.asList(entry.id(),(double)preview.height/preview.width,best.width,best.height,p.isZoomSupported()?p.getMaxZoom():0,quality()));return;
     case "close":close();break;
     case "zoom":
      Camera.Parameters z=cam.getParameters();
      if(z.isZoomSupported()){z.setZoom((int)c.arguments);cam.setParameters(z);}break;
     case "flash":
      Camera.Parameters f=cam.getParameters();
      if(f.getSupportedFlashModes()==null||!f.getSupportedFlashModes().contains(c.arguments))throw new Exception("Flash unavailable on this lens");
      f.setFlashMode((String)c.arguments);cam.setParameters(f);break;
     case "focus":
      Camera.Parameters fp=cam.getParameters();
      if(fp.getSupportedFocusModes().contains("auto")){
       cam.cancelAutoFocus();fp.setFocusMode("auto");
       int x=(int)(1800*((double)c.argument("y")-.5)), y=(int)(1800*(.5-(double)c.argument("x")));
       if(rotation==270){x=-x;y=-y;} if(front)y=-y;
       if(fp.getMaxNumFocusAreas()>0)fp.setFocusAreas(Collections.singletonList(new Camera.Area(new Rect(x-90,y-90,x+90,y+90),900)));
       cam.setParameters(fp);cam.autoFocus((ok,cc)->{});
      }break;
     case "snap":
      cam.takePicture(null,null,(data,cc)->{
       if(cc!=cam||data==null){r.error("camera","Capture interrupted",null);return;}
       jpeg=data;
       try{cc.startPreview();r.success(Studio.preview(data,rotation));}
       catch(Exception e){r.error("image",e.toString(),null);}
      });return;
     case "discard":jpeg=null;break;
     case "save":
      byte[] source=jpeg;
      new Thread(()->{
       try{
        byte[] output=Studio.process(source,rotation,c);
        publish(false,new ByteArrayInputStream(output));
        jpeg=null;runOnUiThread(()->r.success(null));
       }catch(Throwable e){runOnUiThread(()->r.error("save","Could not save. Check free space.",null));}
      }).start();return;
     case "start":startMovie((boolean)c.arguments);break;
     case "stop":stopMovie();break;
     case "view":
      if(last==null)throw new Exception("Take a photo or video first");
      startActivity(new Intent(Intent.ACTION_VIEW).setDataAndType(last,getContentResolver().getType(last)).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION));break;
    }
    r.success(null);
   }catch(Exception e){if(c.method.equals("open")||c.method.equals("start"))close();r.error("camera",e.getMessage()==null?"Camera busy. Retry.":e.getMessage(),null);}
  });
 }
 int quality(){
  for(int q:new int[]{6,5,4,1})if(CamcorderProfile.hasProfile(id,q))return q;
  return 1;
 }
 void startMovie(boolean sound)throws Exception{
  movie=File.createTempFile("nova",".mp4",getCacheDir());
  CamcorderProfile a=CamcorderProfile.get(id,quality());
  cam.unlock();rec=new MediaRecorder();rec.setCamera(cam);
  if(sound)rec.setAudioSource(MediaRecorder.AudioSource.CAMCORDER);
  rec.setVideoSource(MediaRecorder.VideoSource.CAMERA);
  rec.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4);
  rec.setVideoSize(a.videoFrameWidth,a.videoFrameHeight);rec.setVideoFrameRate(a.videoFrameRate);
  rec.setVideoEncodingBitRate(a.videoBitRate);rec.setVideoEncoder(MediaRecorder.VideoEncoder.H264);
  if(sound){rec.setAudioEncodingBitRate(128000);rec.setAudioSamplingRate(44100);rec.setAudioEncoder(MediaRecorder.AudioEncoder.AAC);}
  rec.setOrientationHint(rotation);rec.setOutputFile(movie.getPath());rec.prepare();rec.start();
  getWindow().addFlags(128);
 }
 void stopMovie()throws Exception{
  if(rec==null)return;
  try{rec.stop();publish(true,new FileInputStream(movie));}
  finally{rec.release();rec=null;movie.delete();getWindow().clearFlags(128);try{cam.lock();}catch(Exception ignored){}}
 }
 void publish(boolean vid,InputStream in)throws Exception{
  ContentValues v=new ContentValues();
  v.put("_display_name","NOVA_"+System.currentTimeMillis()+(vid?".mp4":".jpg"));
  v.put("mime_type",vid?"video/mp4":"image/jpeg");v.put("relative_path","DCIM/NovaCam");v.put("is_pending",1);
  ContentResolver cr=getContentResolver();
  Uri u=cr.insert(vid?MediaStore.Video.Media.EXTERNAL_CONTENT_URI:MediaStore.Images.Media.EXTERNAL_CONTENT_URI,v);
  if(u==null)throw new IOException();
  try(InputStream input=in;OutputStream out=cr.openOutputStream(u)){
   byte[] buf=new byte[65536];int n;while((n=input.read(buf))!=-1)out.write(buf,0,n);
  }catch(Exception e){cr.delete(u,null,null);throw e;}
  v.clear();v.put("is_pending",0);cr.update(u,v,null,null);last=u;
 }
 void close(){
  try{stopMovie();}catch(Exception ignored){}
  if(cam!=null){cam.release();cam=null;}
  if(entry!=null){entry.release();entry=null;}
 }
 @Override protected void onPause(){close();super.onPause();}
 @Override public void onRequestPermissionsResult(int code,String[] perms,int[] values){
  super.onRequestPermissionsResult(code,perms,values);
  if(code==71&&permission!=null){permission.success(values.length>0&&values[0]==0);permission=null;}
 }
}
