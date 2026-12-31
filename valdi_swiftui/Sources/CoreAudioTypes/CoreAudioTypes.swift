// The numbers by which sound is described. Each is four letters.

public typealias AudioFormatID = UInt32
public typealias AudioFormatFlags = UInt32
public typealias OSStatus = Int32

public let kAudioFormatLinearPCM: AudioFormatID = 0x6C70636D
public let kAudioFormatMPEG4AAC: AudioFormatID = 0x61616320, kAudioFormatMPEG4AAC_HE: AudioFormatID = 0x61616368, kAudioFormatMPEG4AAC_HE_V2: AudioFormatID = 0x61616370, kAudioFormatMPEG4AAC_LD: AudioFormatID = 0x6161636C
public let kAudioFormatMPEG4AAC_ELD: AudioFormatID = 0x61616365, kAudioFormatMPEGLayer1: AudioFormatID = 0x2E6D7031, kAudioFormatMPEGLayer2: AudioFormatID = 0x2E6D7032, kAudioFormatMPEGLayer3: AudioFormatID = 0x2E6D7033
public let kAudioFormatAppleLossless: AudioFormatID = 0x616C6163, kAudioFormatAppleIMA4: AudioFormatID = 0x696D6134, kAudioFormatULaw: AudioFormatID = 0x756C6177, kAudioFormatALaw: AudioFormatID = 0x616C6177
public let kAudioFormatAC3: AudioFormatID = 0x61632D33, kAudioFormatEnhancedAC3: AudioFormatID = 0x65632D33, kAudioFormatFLAC: AudioFormatID = 0x666C6163, kAudioFormatOpus: AudioFormatID = 0x6F707573
public let kAudioFormatiLBC: AudioFormatID = 0x696C6263, kAudioFormatAMR: AudioFormatID = 0x73616D72

public let kAudioFormatFlagIsFloat: AudioFormatFlags = 1, kAudioFormatFlagIsBigEndian: AudioFormatFlags = 2, kAudioFormatFlagIsSignedInteger: AudioFormatFlags = 4
public let kAudioFormatFlagIsPacked: AudioFormatFlags = 8, kAudioFormatFlagIsNonInterleaved: AudioFormatFlags = 32
