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
}
