/*
 * Minimal COM ABI declarations for the Android D3D8-to-GLES renderer.
 *
 * The renderer only needs the C++ IUnknown base interface and declaration
 * macros used by min-dx8-sdk's d3d8.h. Do not include MinGW's objbase.h:
 * its CRT headers target Win32 and shadow the Android NDK C library.
 */
#pragma once

#include <stdint.h>

#ifndef STDMETHODCALLTYPE
#define STDMETHODCALLTYPE
#endif
#ifndef STDMETHODCALLTYPE
#define STDMETHODCALLTYPE
#endif

#ifndef _GX_COM_GUID_DEFINED
#define _GX_COM_GUID_DEFINED
typedef struct _GUID {
    uint32_t Data1;
    uint16_t Data2;
    uint16_t Data3;
    uint8_t Data4[8];
} GUID;
typedef const GUID *REFGUID;
typedef const GUID *REFIID;
#endif

#ifndef _GX_COM_TYPES_DEFINED
#define _GX_COM_TYPES_DEFINED
typedef int32_t HRESULT;
typedef uint32_t ULONG;
#endif

#ifndef interface
#define interface struct
#endif

#ifndef PURE
#define PURE = 0
#endif
#ifndef THIS
#define THIS
#endif
#ifndef THIS_
#define THIS_
#endif
#ifndef STDMETHOD
#define STDMETHOD(method) virtual HRESULT STDMETHODCALLTYPE method
#endif
#ifndef STDMETHOD_
#define STDMETHOD_(type, method) virtual type STDMETHODCALLTYPE method
#endif
#ifndef DECLARE_INTERFACE_
#define DECLARE_INTERFACE_(iface, baseiface) struct iface : public baseiface
#endif

#ifndef _GX_IUNKNOWN_DEFINED
#define _GX_IUNKNOWN_DEFINED
struct IUnknown {
    virtual HRESULT STDMETHODCALLTYPE QueryInterface(REFIID riid, void **object) = 0;
    virtual ULONG STDMETHODCALLTYPE AddRef() = 0;
    virtual ULONG STDMETHODCALLTYPE Release() = 0;
};
#endif
