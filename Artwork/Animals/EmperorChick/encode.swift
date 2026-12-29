import Foundation
import AVFoundation
import CoreGraphics
import ImageIO
import CoreVideo
import UniformTypeIdentifiers

let size = 1000, count = 100, small = 460
let fps: Int32 = 25
let rgb = CGColorSpace(name: CGColorSpace.sRGB)!
func frame(_ i: Int) -> CGImage {
    let f = URL(fileURLWithPath: String(format:"frames/%03d.png",i))
    let image = CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(f as CFURL,nil)!,0,nil)!
    precondition(image.width == size && image.height == size)
    return image
}
let gif = URL(fileURLWithPath: "Penguin.gif")
let video = URL(fileURLWithPath: "Penguin.mp4")
func exportGif(){
    let dest = CGImageDestinationCreateWithURL(gif as CFURL,UTType.gif.identifier as CFString,count,nil)!
    CGImageDestinationSetProperties(dest,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFLoopCount:0]] as CFDictionary)
    let opts = [kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFDelayTime:0.04,kCGImagePropertyGIFUnclampedDelayTime:0.04]] as CFDictionary
    for i in 0..<count { autoreleasepool {
        let c = CGContext(data:nil,width:small,height:small,bitsPerComponent:8,bytesPerRow:small*4,space:rgb,bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue)!
        c.interpolationQuality = .high
        c.draw(frame(i), in:CGRect(x:0,y:0,width:small,height:small))
        CGImageDestinationAddImage(dest,c.makeImage()!,opts)
    }}
    precondition(CGImageDestinationFinalize(dest))
}
func exportMovie() throws {
    if FileManager.default.fileExists(atPath:video.path) {try FileManager.default.removeItem(at:video)}
    let w = try AVAssetWriter(outputURL:video,fileType:.mp4)
    let settings:[String:Any] = [AVVideoCodecKey:AVVideoCodecType.h264,AVVideoWidthKey:size,AVVideoHeightKey:size,AVVideoCompressionPropertiesKey:[AVVideoAverageBitRateKey:8500000,AVVideoExpectedSourceFrameRateKey:25,AVVideoMaxKeyFrameIntervalKey:50,AVVideoAllowFrameReorderingKey:false]]
    let input = AVAssetWriterInput(mediaType:.video,outputSettings:settings)
    let attrs:[String:Any] = [kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA,kCVPixelBufferWidthKey as String:size,kCVPixelBufferHeightKey as String:size,kCVPixelBufferCGImageCompatibilityKey as String:true,kCVPixelBufferCGBitmapContextCompatibilityKey as String:true]
    let a = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput:input,sourcePixelBufferAttributes:attrs)
    w.add(input)
    guard w.startWriting() else {throw w.error!}
    w.startSession(atSourceTime:.zero)
    for i in 0..<count { try autoreleasepool {
        while !input.isReadyForMoreMediaData {
            guard w.status == .writing else {throw w.error!}
            Thread.sleep(forTimeInterval:0.003)
        }
        var tmp:CVPixelBuffer?
        precondition(CVPixelBufferPoolCreatePixelBuffer(nil,a.pixelBufferPool!,&tmp) == kCVReturnSuccess)
        let b = tmp!
        CVPixelBufferLockBaseAddress(b,[])
        let c = CGContext(data:CVPixelBufferGetBaseAddress(b),width:size,height:size,bitsPerComponent:8,bytesPerRow:CVPixelBufferGetBytesPerRow(b),space:rgb,bitmapInfo:CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue)!
        c.draw(frame(i),in:CGRect(x:0,y:0,width:size,height:size))
        CVPixelBufferUnlockBaseAddress(b,[])
        if !a.append(b,withPresentationTime:CMTime(value:Int64(i),timescale:fps)) {throw w.error!}
    }}
    input.markAsFinished()
    w.endSession(atSourceTime:CMTime(value:Int64(count),timescale:fps))
    let done = DispatchSemaphore(value:0)
    w.finishWriting {done.signal()}
    done.wait()
    guard w.status == .completed else {throw w.error!}
}
do { try exportMovie() } catch { fputs("Video export failed: "+String(describing:error)+"\n",stderr); exit(1) }
exportGif()
