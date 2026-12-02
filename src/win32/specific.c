/*****************************************************************************
 * specific.c: Win32 specific initialization
 *****************************************************************************
 * Copyright (C) 2001-2004, 2010 VLC authors and VideoLAN
 *
 * Authors: Samuel Hocevar <sam@zoy.org>
 *          Gildas Bazin <gbazin@videolan.org>
 *
 * This program is free software; you can redistribute it and/or modify it
 * under the terms of the GNU Lesser General Public License as published by
 * the Free Software Foundation; either version 2.1 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
 * GNU Lesser General Public License for more details.
 *
 * You should have received a copy of the GNU Lesser General Public License
 * along with this program; if not, write to the Free Software Foundation,
 * Inc., 51 Franklin Street, Fifth Floor, Boston MA 02110-1301, USA.
 *****************************************************************************/

#ifdef HAVE_CONFIG_H
# include "config.h"
#endif

#ifndef UNICODE
# define UNICODE
#endif
#include <vlc_common.h>
#include "../libvlc.h"
#include "../lib/libvlc_internal.h"

#include <winsock2.h>

static int system_InitWSA(int hi, int lo)
{
    WSADATA data;

    if (WSAStartup(MAKEWORD(hi, lo), &data) == 0)
    {
        if (LOBYTE(data.wVersion) == 2 && HIBYTE(data.wVersion) == 2)
            return 0;
        /* Winsock DLL is not usable */
        WSACleanup( );
    }
    return -1;
}

/**
 * Initializes Winsock.
 */
void system_Init(void)
{
    if (system_InitWSA(2, 2) && system_InitWSA(1, 1))
        fputs("Error: cannot initialize Winsocks\n", stderr);
}

/*****************************************************************************
 * system_Configure: check for system specific configuration options.
 *****************************************************************************/

/* Must be same as in modules/control/win_msg.c */
typedef struct
{
    int argc;
    int enqueue;
    char data[];
} vlc_ipc_data_t;

/* VLC Gold: the main window of the instance that owns the IPC window */
typedef struct
{
    DWORD pid;
    HWND window;
} vlc_main_window_search_t;

static BOOL CALLBACK FindMainWindow( HWND hwnd, LPARAM data )
{
    vlc_main_window_search_t *search = (vlc_main_window_search_t *)data;
    DWORD pid;

    GetWindowThreadProcessId( hwnd, &pid );
    if( pid != search->pid || !IsWindowVisible( hwnd )
     || GetWindow( hwnd, GW_OWNER ) != NULL )
        return TRUE;
    search->window = hwnd;
    return FALSE;
}

static void RaiseInstanceWindow( HWND ipcwindow )
{
    vlc_main_window_search_t search = { 0, NULL };

    GetWindowThreadProcessId( ipcwindow, &search.pid );
    EnumWindows( FindMainWindow, (LPARAM)&search );
    if( search.window == NULL )
        return;
    if( IsIconic( search.window ) )
        ShowWindow( search.window, SW_RESTORE );
    /* allowed: this process was just started by the user (Explorer) */
    SetForegroundWindow( search.window );
}

void system_Configure( libvlc_int_t *p_this, int i_argc, const char *const ppsz_argv[] )
{
#if WINAPI_FAMILY_PARTITION(WINAPI_PARTITION_DESKTOP)
    const bool one_instance = var_InheritBool( p_this, "one-instance" )
     || ( var_InheritBool( p_this, "one-instance-when-started-from-file" )
       && var_InheritBool( p_this, "started-from-file" ) );

    /* VLC Gold: every instance answers the IPC, not only the ones started in
     * one instance mode: a file opened from the file manager went to a
     * second window when VLC had been started from the Start menu, and that
     * window could not open the media library the first one held. The
     * options only decide whether this instance hands its files over. */
    HANDLE hmutex;

    /* Use a named mutex to check if another instance is already running */
    if( !( hmutex = CreateMutex( 0, TRUE, L"VLC ipc " TEXT(VERSION) ) ) )
    {
        /* Failed for some reason. Just ignore the option and go on as
         * normal. */
        if( one_instance )
            msg_Err( p_this, "one instance mode DISABLED "
                     "(mutex couldn't be created)" );
        return;
    }

    if( GetLastError() != ERROR_ALREADY_EXISTS )
    {
        if( one_instance )
            msg_Info( p_this, "one instance mode ENABLED");
        libvlc_InternalAddIntf( p_this, "win_msg,none" );
        /* Initialization done.
         * Release the mutex to unblock other instances */
        ReleaseMutex( hmutex );
        return;
    }

    if( !one_instance )
    {
        /* another instance answers the IPC, this one runs on its own;
         * unless that one is gone (a VLC stuck on exit keeps the mutex but
         * not its IPC window): then this one answers */
        if( FindWindow( 0, L"VLC ipc " TEXT(VERSION) ) == NULL )
            libvlc_InternalAddIntf( p_this, "win_msg,none" );
        CloseHandle( hmutex );
        return;
    }

    msg_Info( p_this, "one instance mode ENABLED");

    /* Another instance is running */
    HWND ipcwindow;

    /* Wait until the 1st instance is initialized (not forever: a VLC stuck
     * while holding the mutex would block every file opened from Explorer) */
    const DWORD wait = WaitForSingleObject( hmutex, 5000 );
    const bool owned = (wait == WAIT_OBJECT_0 || wait == WAIT_ABANDONED);

    /* Locate the window created by the IPC helper thread of the
     * 1st instance */
    if( !( ipcwindow = FindWindow( 0, L"VLC ipc " TEXT(VERSION) ) ) )
    {
        /* the instance holding the mutex does not answer (stuck on
         * exit): this one answers the next ones */
        msg_Warn( p_this, "no running instance answers, this one will" );
        libvlc_InternalAddIntf( p_this, "win_msg,none" );
        if( owned )
            ReleaseMutex( hmutex );
        CloseHandle( hmutex );
        return;
    }

    /* We assume that the remaining parameters are filenames
     * and their input options */
    if( i_argc > 0 )
    {
        COPYDATASTRUCT wm_data;
        int i_opt;
        vlc_ipc_data_t *p_data;
        size_t i_data = sizeof (*p_data);

        for( i_opt = 0; i_opt < i_argc; i_opt++ )
        {
            i_data += sizeof (size_t);
            i_data += strlen( ppsz_argv[ i_opt ] ) + 1;
        }

        p_data = malloc( i_data );
        p_data->argc = i_argc;
        p_data->enqueue = var_InheritBool( p_this, "playlist-enqueue" );
        i_data = 0;
        for( i_opt = 0; i_opt < i_argc; i_opt++ )
        {
            size_t i_len = strlen( ppsz_argv[ i_opt ] ) + 1;
            memcpy( &p_data->data[i_data], &i_len, sizeof (size_t) );
            i_data += sizeof (size_t);
            memcpy( &p_data->data[i_data], ppsz_argv[ i_opt ], i_len );
            i_data += i_len;
        }
        i_data += sizeof (*p_data);

        /* Send our playlist items to the 1st instance */
        wm_data.dwData = 0;
        wm_data.cbData = i_data;
        wm_data.lpData = p_data;
        /* not SendMessage(): a running VLC that stopped answering would
         * block this one forever; then this one plays the files itself */
        DWORD_PTR result;
        const bool sent = SendMessageTimeout( ipcwindow, WM_COPYDATA, 0,
                                              (LPARAM)&wm_data, SMTO_ABORTIFHUNG,
                                              5000, &result ) != 0;
        free( p_data );
        if( !sent )
        {
            msg_Warn( p_this, "the running instance does not answer" );
            if( owned )
                ReleaseMutex( hmutex );
            CloseHandle( hmutex );
            return;
        }
    }

    /* VLC Gold: show the window that plays the files */
    RaiseInstanceWindow( ipcwindow );

    /* Initialization done.
     * Release the mutex to unblock other instances */
    if( owned )
        ReleaseMutex( hmutex );
    CloseHandle( hmutex );

    /* Bye bye */
    system_End( );
    exit( 0 );
#endif
}

/**
 * Cleans up after system_Init() and system_Configure().
 */
void system_End(void)
{
    /* XXX: In theory, we should not call this if WSAStartup() failed. */
    WSACleanup();
}
