//
//  SFTPUpload.m
//  macSVG
//
//  Created by Douglas Ward on 10/1/13.
//
//

// adapted from -
//
//  DFSSHWrapper
//
//  Created by Daniel Finneran on 23/10/2011.
//  Copyright 2011 Home. All rights reserved.
//
// and libssh2 - http://libssh2.org

#import "SFTPUpload.h"
#import "NetworkSocket.h"

@implementation SFTPUpload

#include "libssh2_config.h"
#include "libssh2.h"
#include "libssh2_sftp.h"

#ifdef HAVE_WINSOCK2_H
# include <winsock2.h>
#endif
#ifdef HAVE_SYS_SOCKET_H
# include <sys/socket.h>
#endif
#ifdef HAVE_NETINET_IN_H
# include <netinet/in.h>
#endif
#ifdef HAVE_SYS_SELECT_H
# include <sys/select.h>
#endif
# ifdef HAVE_UNISTD_H
#include <unistd.h>
#endif
#ifdef HAVE_ARPA_INET_H
# include <arpa/inet.h>
#endif
#ifdef HAVE_SYS_TIME_H
# include <sys/time.h>
#endif

#include <sys/types.h>
#include <fcntl.h>
#include <errno.h>
#include <stdio.h>
#include <ctype.h>
#include <time.h>

static int waitsocket(int socket_fd, LIBSSH2_SESSION *session)
{
    struct timeval timeout;
    int rc;
    fd_set fd;
    fd_set *writefd = NULL;
    fd_set *readfd = NULL;
    int dir;

    timeout.tv_sec = 10;
    timeout.tv_usec = 0;

    FD_ZERO(&fd);

    FD_SET(socket_fd, &fd);

    /* now make sure we wait in the correct direction */
    dir = libssh2_session_block_directions(session);

    if(dir & LIBSSH2_SESSION_BLOCK_INBOUND)
        readfd = &fd;

    if(dir & LIBSSH2_SESSION_BLOCK_OUTBOUND)
        writefd = &fd;

    rc = select(socket_fd + 1, readfd, writefd, NULL, &timeout);

    return rc;
}


static NSError * uploadError(NSString * message, LIBSSH2_SESSION * session, LIBSSH2_SFTP * sftp_session)
{
    if (libssh2_session_last_errno(session) != LIBSSH2_ERROR_SFTP_PROTOCOL)
    {
        message = @"The connection to the server was lost.";
    }
    else
    {
        NSDictionary * reasons = @{@(LIBSSH2_FX_NO_SUCH_FILE): @"No such file or folder.", @(LIBSSH2_FX_NO_SUCH_PATH): @"No such file or folder.",
                @(LIBSSH2_FX_PERMISSION_DENIED): @"Permission denied.", @(LIBSSH2_FX_WRITE_PROTECT): @"Permission denied.",
                @(LIBSSH2_FX_NO_SPACE_ON_FILESYSTEM): @"The server is full.", @(LIBSSH2_FX_QUOTA_EXCEEDED): @"The server is full."};
        NSString * reason = reasons[@(libssh2_sftp_last_error(sftp_session))];
        message = (reason != nil) ? [NSString stringWithFormat:@"%@ %@", message, reason] : message;
    }
    return [NSError errorWithDomain:@"MacSVGNetworkError" code:12 userInfo:@{NSLocalizedDescriptionKey: message}];
}

const NSInteger MacSVGFileIsMissingErrorCode = 13;

- (NSError *)execSFTPUploadData:(NSData *)fileData hostaddr:(NSString *)hostaddrString port:(NSString *)portString
        user:(NSString *)usernameString password:(NSString *)passwordString
        sftppath:(NSString *)sftppathString finalPath:(NSString *)finalPathString
{
    //int sock, i, auth_pw = 1;
    int sock, auth_pw = 1;
    LIBSSH2_SESSION *session;
    const char *username="username";
    const char *password="password";
    //const char *loclfile="sftp_write_nonblock.c";
    const char *sftppath="/tmp/sftp_write_nonblock.c";
    int rc;
    //FILE *local;
    LIBSSH2_SFTP *sftp_session;
    LIBSSH2_SFTP_HANDLE *sftp_handle;
    //char mem[1024 * 100];
    //size_t nread;
    //char *ptr;
    //time_t start;
    //long total = 0;
    //int duration;

    NSError * resultError = NULL;

#ifdef WIN32
    WSADATA wsadata;

    WSAStartup(MAKEWORD(2,0), &wsadata);
#endif

/*
    if (argc > 1) {
        hostaddr = inet_addr(argv[1]);
    } else {
        hostaddr = htonl(0x7F000001);
    }
    if (argc > 2) {
        username = argv[2];
    }
    if (argc > 3) {
        password = argv[3];
    }
    if (argc > 4) {
        loclfile = argv[4];
    }
    if (argc > 5) {
        sftppath = argv[5];
    }
*/

    username = [usernameString UTF8String];
    password = [passwordString UTF8String];
    sftppath = [sftppathString UTF8String];

    rc = libssh2_init (0);
    if (rc != 0) {
        fprintf (stderr, "libssh2 initialization failed (%d)\n", rc);
        //return 1;
        NSString * errorString = [NSString stringWithFormat:@"libssh2 initialization failed (%d)", rc];
        resultError = [NSError errorWithDomain:errorString code:1 userInfo:NULL];
        goto finalExit;
    }

/*
    local = fopen(loclfile, "rb");
    if (!local) {
        fprintf(stderr, "Can't open local file %s\n", loclfile);
        //return -1;
    }
*/

    /*
     * The application code is responsible for creating the socket
     * and establishing the connection
     */
    sock = MacSVGConnectToHost(hostaddrString, portString, &resultError);
    if (sock < 0)
    {
        goto finalExit;
    }

    /* Create a session instance
        */
    session = libssh2_session_init();
    if(!session)
    {
        //return -1;
        NSString * errorString = [NSString stringWithFormat:@"SSH session failed to initialize"];
        resultError = [NSError errorWithDomain:errorString code:3 userInfo:NULL];
        goto finalExit;
    }

    /* Since we have set non-blocking, tell libssh2 we are non-blocking */
    libssh2_session_set_blocking(session, 0);

    /* ... start it up. This will trade welcome banners, exchange keys,
        * and setup crypto, compression, and MAC layers
        */
    rc = MacSVGStartSession(session, sock, hostaddrString, portString, &resultError);
    if (rc)
    {
        libssh2_session_free(session);
        close(sock);
        goto finalExit;
    }


    if (auth_pw) {
        /* We could authenticate via password */
        while ((rc = libssh2_userauth_password(session, username, password)) ==
               LIBSSH2_ERROR_EAGAIN);
        if (rc) {
            fprintf(stderr, "Authentication by password failed.\n");
            NSString * errorString = [NSString stringWithFormat:@"SSH authentication by password failed"];
            resultError = [NSError errorWithDomain:errorString code:6 userInfo:NULL];
            goto shutdown;
        }
    } else {
        /* Or by public key */
        while ((rc = libssh2_userauth_publickey_fromfile(session, username,
                                                         "/home/username/.ssh/id_rsa.pub",
                                                         "/home/username/.ssh/id_rsa",
                                                         password)) ==
               LIBSSH2_ERROR_EAGAIN);
    if (rc) {
            fprintf(stderr, "\tAuthentication by public key failed\n");
            NSString * errorString = [NSString stringWithFormat:@"SSH authentication by public key failed"];
            resultError = [NSError errorWithDomain:errorString code:7 userInfo:NULL];
            goto shutdown;
        }
    }

    fprintf(stderr, "libssh2_sftp_init()!\n");
    do {
        sftp_session = libssh2_sftp_init(session);

        if (!sftp_session && (libssh2_session_last_errno(session) != LIBSSH2_ERROR_EAGAIN))
        {
            char * errorMsg = NULL;
            int errorMsgLength = 0;
            int want_buf = 0;
            int errorInt = libssh2_session_last_error(session, &errorMsg,
                    &errorMsgLength, want_buf);
            NSString * sshErrorString = @(errorMsg);
            
            NSLog(@"Unable to open SFTP session: %@, %d",
                    sshErrorString, errorInt);
            
            NSString * errorString = [NSString stringWithFormat:@"Unable to open SSH channel for SCP: %@, %d",
                    sshErrorString, libssh2_session_last_errno(session)];
            resultError = [NSError errorWithDomain:errorString code:8 userInfo:NULL];
            goto shutdown;

        }
    } while (!sftp_session);

    if (fileData == nil)
    {
        const char * oldFile = [finalPathString stringByAppendingString:@"~"].UTF8String;
        while (libssh2_sftp_rename(sftp_session, oldFile, finalPathString.UTF8String) == LIBSSH2_ERROR_EAGAIN) waitsocket(sock, session);
        while (libssh2_sftp_unlink(sftp_session, sftppath) == LIBSSH2_ERROR_EAGAIN) waitsocket(sock, session);
        libssh2_sftp_shutdown(sftp_session);
        goto shutdown;
    }

    fprintf(stderr, "libssh2_sftp_open()!\n");
    /* Request a file via SFTP */
    do {
        sftp_handle =
        libssh2_sftp_open_ex(sftp_session, sftppath, (unsigned int)strlen(sftppath),
                          LIBSSH2_FXF_WRITE|LIBSSH2_FXF_CREAT|LIBSSH2_FXF_TRUNC,
                          LIBSSH2_SFTP_S_IRUSR|LIBSSH2_SFTP_S_IWUSR|
                          LIBSSH2_SFTP_S_IRGRP|LIBSSH2_SFTP_S_IROTH,
                          LIBSSH2_SFTP_OPENFILE);

        if (!sftp_handle &&
            (libssh2_session_last_errno(session) != LIBSSH2_ERROR_EAGAIN))
        {
            //fprintf(stderr, "Unable to open file with SFTP\n");
            //goto shutdown;
            resultError = uploadError(@"The file could not be made on the server.", session, sftp_session);
            goto shutdown;
        }
    } while (!sftp_handle);

    fprintf(stderr, "libssh2_sftp_open() is done, now send data!\n");

    //start = time(NULL);

/*
    do {
        nread = fread(mem, 1, sizeof(mem), local);
        
        if (nread <= 0) {
            // end of file
            break;
        }
        ptr = mem;

        total += nread;

        do {
            // write data in a loop until we block
            while ((rc = libssh2_sftp_write(sftp_handle, ptr, nread)) == LIBSSH2_ERROR_EAGAIN)
            {
                waitsocket(sock, session);
            }
            if(rc < 0)
            {
                break;
            }
            ptr += rc;
            nread -= rc;

        } while (nread);
    } while (rc > 0);
*/

    NSInteger dataSize = fileData.length;
    //NSLog(@"dataSize = %ld", dataSize);
    off_t got=0;

    while(got < dataSize)
    {
        char mem[1024 * 100];
        NSInteger amount=sizeof(mem);
        NSInteger rc2 = 0;

        if((dataSize - got) < amount)
        {
            amount = dataSize - got;
        }
        
        NSRange outputRange = NSMakeRange(got, amount);  // dsward calc output range
        [fileData getBytes:&mem range:outputRange];    // dsward get output data
        
        //NSLog(@"amount = %ld", amount);
        //NSLog(@"got = %lld", got);
        
        if(amount > 0)
        {
            //write(1, mem, rc);
            //rc2 = libssh2_channel_write(channel, mem, amount);

            while ((rc2 = libssh2_sftp_write(sftp_handle, mem, amount)) == LIBSSH2_ERROR_EAGAIN)
            {
                waitsocket(sock, session);
            }
        }
        
        if (rc2 < 0)
        {
            NSLog(@"SFTP write error");
            NSString * errorString = [NSString stringWithFormat:@"SFTP write error (%ld)", (long)rc2];
            resultError = [NSError errorWithDomain:errorString code:10 userInfo:NULL];
            break;
        }
        
        got += rc2;
    }


    //duration = (int)(time(NULL)-start);
    //fprintf(stderr, "%ld bytes in %d seconds makes %.1f bytes/sec\n",
    //       total, duration, total/(double)duration);


    //fclose(local);
    // a server that is out of space can tell it as late as here
    while ((rc = libssh2_sftp_close(sftp_handle)) == LIBSSH2_ERROR_EAGAIN)
    {
        waitsocket(sock, session);
    }
    if ((rc != 0) && (resultError == NULL))
    {
        NSString * errorString = [NSString stringWithFormat:@"SFTP close error (%d)", rc];
        resultError = [NSError errorWithDomain:errorString code:11 userInfo:NULL];
    }
    
    if (resultError == NULL)
    {
        resultError = [self giveFileAtPath:sftppathString finalPath:finalPathString size:fileData.length
                session:session sftp:sftp_session socket:sock];
    }
    else
    {
        while (libssh2_sftp_unlink(sftp_session, sftppath) == LIBSSH2_ERROR_EAGAIN) waitsocket(sock, session);
    }
    libssh2_sftp_shutdown(sftp_session);

shutdown:

    while (libssh2_session_disconnect(session, "Normal Shutdown")
           == LIBSSH2_ERROR_EAGAIN);
    libssh2_session_free(session);

#ifdef WIN32
    closesocket(sock);
#else
    close(sock);
#endif
    fprintf(stderr, "all done\n");

finalExit:

    libssh2_exit();

    return resultError;
}

// Leaves the server as it was if it fails
- (NSError *)giveFileAtPath:(NSString *)path finalPath:(NSString *)finalPath size:(NSUInteger)size
        session:(LIBSSH2_SESSION *)session sftp:(LIBSSH2_SFTP *)sftp_session socket:(int)sock
{
    const char * newFile = path.UTF8String;
    const char * file = finalPath.UTF8String;
    const char * oldFile = [finalPath stringByAppendingString:@"~"].UTF8String;
    NSError * error = NULL;
    BOOL keptOldFile = NO;
    int rc;

    // Ask for the size, because not every server tells when it could not write all of the file
    LIBSSH2_SFTP_ATTRIBUTES attributes = {0};
    while ((rc = libssh2_sftp_stat(sftp_session, newFile, &attributes)) == LIBSSH2_ERROR_EAGAIN) waitsocket(sock, session);
    if (rc != 0)
    {
        error = uploadError(@"The file did not arrive on the server.", session, sftp_session);
    }
    else if ((attributes.flags & LIBSSH2_SFTP_ATTR_SIZE) && (attributes.filesize != size))
    {
        error = [NSError errorWithDomain:@"MacSVGNetworkError" code:5
                userInfo:@{NSLocalizedDescriptionKey: @"The file did not arrive complete on the server. Check that the server is not full."}];
    }

    if (error == NULL)
    {
        // There is no present file if the name is new. Renaming does not replace a file.
        while ((rc = libssh2_sftp_stat(sftp_session, file, &attributes)) == LIBSSH2_ERROR_EAGAIN) waitsocket(sock, session);
        if (rc == 0)
        {
            while (libssh2_sftp_unlink(sftp_session, oldFile) == LIBSSH2_ERROR_EAGAIN) waitsocket(sock, session);
            while ((rc = libssh2_sftp_rename(sftp_session, file, oldFile)) == LIBSSH2_ERROR_EAGAIN) waitsocket(sock, session);
            keptOldFile = (rc == 0);
        }

        while ((rc = libssh2_sftp_rename(sftp_session, newFile, file)) == LIBSSH2_ERROR_EAGAIN) waitsocket(sock, session);
        if (rc == 0)
        {
            return NULL;
        }
        error = uploadError(@"The server could not give the file its name.", session, sftp_session);
    }

    if (keptOldFile)
    {
        while ((rc = libssh2_sftp_rename(sftp_session, oldFile, file)) == LIBSSH2_ERROR_EAGAIN) waitsocket(sock, session);
        if (rc != 0)
        {
            return [NSError errorWithDomain:@"MacSVGNetworkError" code:MacSVGFileIsMissingErrorCode userInfo:error.userInfo];
        }
    }
    while (libssh2_sftp_unlink(sftp_session, newFile) == LIBSSH2_ERROR_EAGAIN) waitsocket(sock, session);
    return error;
}

@end
