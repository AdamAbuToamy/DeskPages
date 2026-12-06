using System;
using System.IO;
using System.Text;
using System.Security.Cryptography;
using System.Windows.Forms;
using Microsoft.Win32;
using System.Runtime.InteropServices;
public static class DeskPagesSnapshotScope {
 [StructLayout(LayoutKind.Sequential)]struct Point{public int X,Y;}
 [DllImport("user32.dll")]static extern IntPtr MonitorFromPoint(Point point,uint flags);
 [DllImport("shcore.dll")]static extern int GetDpiForMonitor(IntPtr monitor,int kind,out uint x,out uint y);
 [StructLayout(LayoutKind.Sequential)]struct ScrollInfo{public uint Size,Mask;public int Min,Max;public uint Page;public int Pos,Track;}
 [DllImport("user32.dll")]static extern bool GetScrollInfo(IntPtr window,int bar,ref ScrollInfo info);
 [DllImport("user32.dll",CharSet=CharSet.Unicode)]static extern IntPtr FindWindowW(string cls,string title);
 [DllImport("user32.dll",CharSet=CharSet.Unicode)]static extern IntPtr FindWindowExW(IntPtr parent,IntPtr after,string cls,string title);
 delegate bool EnumWindow(IntPtr window,IntPtr data);
 [DllImport("user32.dll")]static extern bool EnumWindows(EnumWindow callback,IntPtr data);
 public static string ViewportStamp(IntPtr icons){
  if(icons==IntPtr.Zero)return "";int[] pos=new int[2];
  for(int axis=0;axis<2;axis++){var info=new ScrollInfo{Size=(uint)Marshal.SizeOf(typeof(ScrollInfo)),Mask=4};if(GetScrollInfo(icons,axis,ref info))pos[axis]=info.Pos;}
  // Preserve existing zero-origin scope identities across this upgrade.
  return pos[0]==0 && pos[1]==0?"":"|viewport="+pos[0]+","+pos[1];
 }
 static string DesktopViewport(){
  IntPtr icons=IntPtr.Zero;
  EnumWindow find=delegate(IntPtr window,IntPtr data){var view=FindWindowExW(window,IntPtr.Zero,"SHELLDLL_DefView",null);if(view!=IntPtr.Zero)icons=FindWindowExW(view,IntPtr.Zero,"SysListView32",null);return icons==IntPtr.Zero;};
  find(FindWindowW("Progman",null),IntPtr.Zero);if(icons==IntPtr.Zero)EnumWindows(find,IntPtr.Zero);
  return ViewportStamp(icons);
 }
 public static string Hash(string context){
  var b=new StringBuilder("DeskPagesSnapshot6|").Append(System.Globalization.CultureInfo.CurrentUICulture.Name).Append(context);
  var font=System.Drawing.SystemFonts.IconTitleFont;
  b.Append('|').Append(Environment.OSVersion.Version).Append('|').Append(font.Name).Append('|').Append(font.SizeInPoints).Append('|').Append(font.Style).Append('|').Append(SystemInformation.IconSize).Append('|').Append(SystemInformation.IconSpacingSize).Append('|').Append(SystemInformation.HighContrast);
  foreach(var screen in Screen.AllScreens){b.Append('|').Append(screen.DeviceName).Append(screen.WorkingArea).Append(screen.Bounds);uint x,y;if(GetDpiForMonitor(MonitorFromPoint(new Point{X=screen.Bounds.Left,Y=screen.Bounds.Top},2),0,out x,out y)==0)b.Append('|').Append(x).Append(':').Append(y);}
  foreach(var path in new[]{@"Control Panel\Desktop",@"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize",@"Software\Microsoft\Windows\DWM"})using(var key=Registry.CurrentUser.OpenSubKey(path)){
   if(key==null)continue;foreach(var name in new[]{"Wallpaper","WallPaperStyle","TileWallpaper","AppsUseLightTheme","SystemUsesLightTheme","ColorizationColor","AccentColor"}){var value=key.GetValue(name);b.Append('|').Append(name).Append('=').Append(value);if(name=="Wallpaper" && value is string && File.Exists((string)value))b.Append(File.GetLastWriteTimeUtc((string)value).Ticks);}
  }
  b.Append(DesktopViewport());
  using(var hash=SHA256.Create())return BitConverter.ToString(hash.ComputeHash(Encoding.UTF8.GetBytes(b.ToString()))).Replace("-","");
 }
}
