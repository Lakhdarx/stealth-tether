// Radios: airplane mode through the undocumented IRadioManager COM interface
// (the same master switch the Quick Settings "Airplane mode" tile uses).
// Wi-Fi / Bluetooth individual radios are handled in PowerShell (Core.ps1) via WinRT.
using System;
using System.Runtime.InteropServices;

namespace StealthTether
{
    public static class Radios
    {
        // GetSystemRadioState(pbEnabled): enabled = radios ON = airplane OFF.
        // SetSystemRadioState(FALSE) = airplane ON, (TRUE) = airplane OFF.
        // Source: github.com/fafalone/RadioMan (reverse engineered, undocumented).
        public static bool IsAirplaneOn()
        {
            var rm = CreateRm();
            try
            {
                int enabled, p2, p3;
                Check(rm.GetSystemRadioState(out enabled, out p2, out p3));
                return enabled == 0;
            }
            finally { Marshal.ReleaseComObject(rm); }
        }

        public static void SetAirplane(bool on)
        {
            var rm = CreateRm();
            try { Check(rm.SetSystemRadioState(on ? 0 : 1)); }
            finally { Marshal.ReleaseComObject(rm); }
        }

        static readonly Guid CLSID_RadioManagementAPI = new Guid("581333F6-28DB-41BE-BC7A-FF201F12F3F6");

        static IRadioManager CreateRm()
        {
            Type t = Type.GetTypeFromCLSID(CLSID_RadioManagementAPI, true);
            return (IRadioManager)Activator.CreateInstance(t);
        }

        static void Check(int hr) { if (hr < 0) Marshal.ThrowExceptionForHR(hr); }

        [ComImport, Guid("db3afbfb-08e6-46c6-aa70-bf9a34c30ab7"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        interface IRadioManager
        {
            [PreserveSig] int IsRMSupported(out int state);
            [PreserveSig] int GetUIRadioInstances([MarshalAs(UnmanagedType.IUnknown)] out object instances);
            [PreserveSig] int GetSystemRadioState(out int enabled, out int p2, out int reason);
            [PreserveSig] int SetSystemRadioState(int enabled);
            [PreserveSig] int Refresh();
            [PreserveSig] int OnHardwareSliderChange(int p1, int p2);
        }
    }
}
