using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Windows.Forms;

// The standard Windows folder picker supports pasting a location in the address bar.
internal static class FolderPicker
{
    [ComImport, Guid("42f85136-db7e-439c-85f1-e4075d135fc8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IFileDialog
    {
        [PreserveSig] int Show(IntPtr owner);
        void SetFileTypes();
        void SetFileTypeIndex();
        void GetFileTypeIndex();
        void Advise();
        void Unadvise();
        void SetOptions(uint flags);
        void GetOptions(out uint flags);
        void SetDefaultFolder(IShellItem item);
        void SetFolder(IShellItem item);
        void GetFolder();
        void GetCurrentSelection();
        void SetFileName();
        void GetFileName();
        void SetTitle([MarshalAs(UnmanagedType.LPWStr)] string title);
        void SetOkButtonLabel([MarshalAs(UnmanagedType.LPWStr)] string label);
        void SetFileNameLabel();
        void GetResult(out IShellItem item);
    }

    [ComImport, Guid("43826d1e-e718-42ee-bc55-a1e261c37bfe"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IShellItem
    {
        void BindToHandler();
        void GetParent();
        void GetDisplayName(uint type, [MarshalAs(UnmanagedType.LPWStr)] out string name);
    }

    [DllImport("shell32.dll",CharSet=CharSet.Unicode,ExactSpelling=true)]
    static extern int SHCreateItemFromParsingName(string path, IntPtr context, ref Guid iid, out IShellItem item);

    internal static string Choose(Form owner, string initial)
    {
        var path = Directory.Exists(initial) ? initial : Environment.GetFolderPath(Environment.SpecialFolder.MyMusic);
        IFileDialog dialog=null;
        IShellItem start=null, result=null;
        try
        {
            dialog=(IFileDialog)Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid("dc1c5a9c-e88a-4dde-a5a1-60f82a20aef7")));
            uint flags;
            dialog.GetOptions(out flags);
            dialog.SetOptions(flags | 0x20u | 0x40u | 0x800u | 0x02000000u);
            dialog.SetTitle("Auralis · Choisis ton dossier de musique");
            dialog.SetOkButtonLabel("Choisir ce dossier");
            var iid=typeof(IShellItem).GUID;
            if (path.Length>0 && SHCreateItemFromParsingName(path,IntPtr.Zero,ref iid,out start)==0)
                dialog.SetFolder(start);
            int hr=dialog.Show(owner.Handle);
            if (hr==unchecked((int)0x800704C7))return null;
            Marshal.ThrowExceptionForHR(hr);
            dialog.GetResult(out result);
            string selected;
            result.GetDisplayName(0x80058000u,out selected);
            return selected;
        }
        catch (Exception)
        {
            using (var simple=new FolderBrowserDialog { Description="Choisis ton dossier de musique.", ShowNewFolderButton=false, SelectedPath=path })
                return simple.ShowDialog(owner)==DialogResult.OK?simple.SelectedPath:null;
        }
        finally
        {
            if (start!=null) Marshal.ReleaseComObject(start);
            if (result!=null) Marshal.ReleaseComObject(result);
            if (dialog!=null) Marshal.ReleaseComObject(dialog);
        }
    }
}
