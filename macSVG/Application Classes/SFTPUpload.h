//
//  SFTPUpload.h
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

#import <Foundation/Foundation.h>

// The connection was lost while the old file had the tilde. Call again without data to give it its name back.
extern const NSInteger MacSVGFileIsMissingErrorCode;

@interface SFTPUpload : NSObject

// Writes the data to sftppath, and then gives it the name finalPath. A file that has this name already gets a tilde at the
// end of its name. Needs no commands, because some servers allow only SFTP.
- (NSError *)execSFTPUploadData:(NSData *)fileData hostaddr:(NSString *)hostaddrString port:(NSString *)portString
        user:(NSString *)usernameString password:(NSString *)passwordString
        sftppath:(NSString *)sftppathString finalPath:(NSString *)finalPathString;

@end
