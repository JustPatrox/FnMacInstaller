import Foundation
import CryptoKit
import Darwin
let args=CommandLine.arguments
func fail(_ text:String)->Never {FileHandle.standardError.write(Data((text+"\n").utf8));exit(2)}
do {
 if args.count==4 && args[1]=="--generate" {
  guard !FileManager.default.fileExists(atPath:args[2]),!FileManager.default.fileExists(atPath:args[3]) else {fail("A key already exists; no key was overwritten.")}
  let key=Curve25519.Signing.PrivateKey()
  try key.rawRepresentation.write(to:URL(fileURLWithPath:args[2]),options:.atomic)
  try FileManager.default.setAttributes([.posixPermissions:0o600],ofItemAtPath:args[2])
  try key.publicKey.rawRepresentation.write(to:URL(fileURLWithPath:args[3]),options:.atomic)
  print("UPDATE_SIGNING_KEYS_CREATED")
 } else if args.count==5 && args[1]=="--sign" {
  let key=try Curve25519.Signing.PrivateKey(rawRepresentation:Data(contentsOf:URL(fileURLWithPath:args[2])))
  let bytes=try Data(contentsOf:URL(fileURLWithPath:args[3]))
  try key.signature(for:bytes).write(to:URL(fileURLWithPath:args[4]),options:.atomic)
  print("UPDATE_MANIFEST_SIGNED")
 } else if args.count==5 && args[1]=="--verify" {
  let key=try Curve25519.Signing.PublicKey(rawRepresentation:Data(contentsOf:URL(fileURLWithPath:args[2])))
  guard key.isValidSignature(try Data(contentsOf:URL(fileURLWithPath:args[4])),for:try Data(contentsOf:URL(fileURLWithPath:args[3]))) else {fail("UPDATE_MANIFEST_SIGNATURE=INVALID")}
  print("UPDATE_MANIFEST_SIGNATURE=VALID")
 } else {fail("Usage: Sign --generate PRIVATE_KEY PUBLIC_KEY | --sign PRIVATE_KEY MANIFEST SIGNATURE | --verify PUBLIC_KEY MANIFEST SIGNATURE")}
} catch {fail(error.localizedDescription)}
