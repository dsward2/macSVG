//
//  NetworkSocket.h
//  macSVG
//
//  Opens the connections used by the SFTP, SCP and SSH classes.
//

#import <Foundation/Foundation.h>
#include "libssh2.h"

// Connects to a host name or address (IPv4 or IPv6). An empty port means 22.
// Returns a socket, or -1 with an error that can be shown to the user.
int MacSVGConnectToHost(NSString * host, NSString * port, NSError ** error);

// Starts the SSH session on a connected socket, and makes sure that this is the right server, before any
// password is sent. Asks the user if macSVG does not know the server, or if its key has changed.
// Returns 0, or a libssh2 error code with an error that can be shown to the user.
int MacSVGStartSession(LIBSSH2_SESSION * session, int sock, NSString * host, NSString * port, NSError ** error);
