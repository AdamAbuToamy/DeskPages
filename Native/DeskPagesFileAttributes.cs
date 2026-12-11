using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
// Fresh metadata, not an attribute cache. Missing entries avoid managed
// exceptions; all other I/O/access failures still fail the page verification.
public static class DeskPagesFileAttributes {
 [DllImport("kernel32.dll",CharSet=CharSet.Unicode,ExactSpelling=true,SetLastError=true)]
 static extern uint GetFileAttributesW(string path);
 public static int Read(string path){
  if(string.IsNullOrWhiteSpace(path)||path.IndexOf('\0')>=0)throw new ArgumentException("Invalid verification path.");
  uint value=GetFileAttributesW(path);
  if(value!=0xffffffff)return checked((int)value);
  int error=Marshal.GetLastWin32Error();
  if(error==2 || error==3)return -1;
  throw new Win32Exception(error,"Cannot verify current file attributes.");
 }
 // One invocation per settle sample; attributes remain fresh, never cached.
 public static void VerifyMembership(string[] paths,bool[] expected,string[] visible,bool physical){
  if(paths==null || expected==null || paths.Length!=expected.Length)throw new ArgumentException("Invalid visibility plan.");
  var keys=new System.Collections.Generic.HashSet<string>(visible??new string[0],StringComparer.OrdinalIgnoreCase);
  for(int i=0;i<paths.Length;i++){
   int attrs=Read(paths[i]);if(attrs<0 || (attrs&1024)!=0)continue;
   bool shown=keys.Contains(paths[i]);
   if(physical){bool hidden=(attrs&2)!=0;bool shouldHide=!expected[i];if(hidden!=shouldHide || (shouldHide && (attrs&6)!=6))throw new InvalidOperationException("Physical file visibility does not match the target page; transition blocked.");}
   if(expected[i] && !shown)throw new InvalidOperationException("Page view is incomplete; layout saving is blocked.");
   if(!expected[i] && shown)throw new InvalidOperationException("Page view contains another page; layout saving is blocked.");
  }
 }
}
