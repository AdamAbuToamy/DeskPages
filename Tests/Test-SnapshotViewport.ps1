$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
$source=[IO.File]::ReadAllText((Join-Path $root 'Native/DeskPagesSnapshotScope.cs'))
$fixture=@'
public static class ViewportFixture {
 [StructLayout(LayoutKind.Sequential)]struct Scroll {public uint Size,Mask;public int Min,Max;public uint Page;public int Pos,Track;}
 [DllImport("user32.dll")]static extern int SetScrollInfo(IntPtr window,int bar,ref Scroll value,bool redraw);
 public static void Run(){
  using(var control=new Control()){
   IntPtr hwnd=control.Handle;
   var value=new Scroll{Size=(uint)Marshal.SizeOf(typeof(Scroll)),Mask=7,Min=0,Max=500,Page=20,Pos=0};
   SetScrollInfo(hwnd,0,ref value,false);SetScrollInfo(hwnd,1,ref value,false);
   if(DeskPagesSnapshotScope.ViewportStamp(hwnd)!="")throw new Exception("Zero viewport changed existing snapshot identities");
   value.Pos=73;SetScrollInfo(hwnd,1,ref value,false);
   if(DeskPagesSnapshotScope.ViewportStamp(hwnd)!="|viewport=0,73")throw new Exception("Real viewport offset was ignored");
   value.Pos=0;SetScrollInfo(hwnd,1,ref value,false);
   if(DeskPagesSnapshotScope.ViewportStamp(hwnd)!="")throw new Exception("Restored viewport did not restore identity");
  }
 }
}
'@
Add-Type -TypeDefinition ($source+"`n"+$fixture) -ReferencedAssemblies @('System.Windows.Forms','System.Drawing')
[ViewportFixture]::Run()
Write-Host 'PASS: actual owned Win32 scrollbar offsets change viewport identity; repeated zero-origin hints retain existing persisted identities. No Explorer changes.'
