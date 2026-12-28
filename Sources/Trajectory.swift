import Foundation
import simd

typealias Position = SIMD3<Float>
struct Sites {
    var count: Int
    var indices: [Int]
    var chain: [Int]
    var labels: [String]
    var trace: Bool

    static func cloud(_ n:Int) -> Sites {
        Sites(count:n,indices:Array(0..<n),chain:Array(repeating:0,count:n),labels:[],trace:false)
    }
    func accepts(_ n:Int) throws {
        guard count==n else {throw Issue("PDB has \(count) atoms, trajectory has \(n)")}
    }
}

struct PDB {
    let sites:Sites
    var models=[[Position]]()
    init(_ file:URL, topologyOnly:Bool=false) throws {
        let data=try Data(contentsOf:file,options:.mappedIfSafe)
        var models=[[Position]]()
        var atoms=[String](),xyz=[Position](),anchors=[Int](),chain=[Int](),names=[String]()
        var previous="",lastResidue="",segment=0,breakChain=true
        func done() throws {
            if xyz.isEmpty {return}
            guard xyz.count==atoms.count else {throw Issue("PDB models have different atom counts")}
            if !topologyOnly {
                let points=anchors.isEmpty ? xyz:anchors.map{xyz[$0]}
                guard (models.count+1)*points.count <= 10_000_000 else {throw Issue("Large PDB ensemble: convert to XTC or DCD")}
                models.append(points)
            }
            xyz=[];breakChain=true
        }
        for line in data.split(whereSeparator:{$0==10 || $0==13}) {
            func field(_ a:Int,_ b:Int)->String {
                String(decoding:line.dropFirst(a).prefix(b-a),as:UTF8.self).trimmingCharacters(in:.whitespaces)
            }
            let op=field(0,6)
            if op=="TER" {breakChain=true;continue}
            if op=="ENDMDL" || op=="END" || op=="MODEL" {
                if topologyOnly && !xyz.isEmpty {break}
                try done()
                if op=="END" {break}
                continue
            }
            guard op=="ATOM" || op=="HETATM" else {continue}
            guard line.count>=54,let x=Float(field(30,38)),let y=Float(field(38,46)),let z=Float(field(46,54)),
                  x.isFinite,y.isFinite,z.isFinite else {throw Issue("Bad PDB coordinates at atom \(xyz.count+1)")}
            let name=field(12,16),res=field(17,20),id=field(21,22)
            let key=field(12,27)
            if !models.isEmpty {
                guard xyz.count<atoms.count,atoms[xyz.count]==key else {throw Issue("PDB models have different atom order")}
            } else {
                atoms.append(key)
                if breakChain || previous != id {
                    segment+=1;breakChain=false;previous=id;lastResidue=""
                }
                let residue=field(21,27)
                let protein=name=="CA" && (op=="ATOM" || ["MSE","HYP","SEP","TPO","PTR"].contains(res)) && field(76,78) != "CA"
                let nucleic=name=="P" && ["A","U","G","C","T","DA","DC","DG","DT","DU","I"].contains(res)
                if (protein || nucleic) && lastResidue != residue {
                    if chain.last != segment { names.append(id.isEmpty ? String(names.count+1) : id) }
                    anchors.append(xyz.count);chain.append(segment);lastResidue=residue
                }
            }
            xyz.append(Position(x,y,z))
        }
        try done()
        guard !atoms.isEmpty else {throw Issue("PDB contains no atoms")}
        self.models=models
        sites=anchors.isEmpty ? .cloud(atoms.count) : Sites(count:atoms.count,indices:anchors,chain:chain,labels:names,trace:true)
    }
}

private struct Binary {
    let data:Data
    var big:Bool
    init(_ file:URL,big:Bool) throws {
        data=try Data(contentsOf:file,options:.alwaysMapped);self.big=big
    }
    func word(_ at:Int) throws -> UInt32 {
        guard at>=0,at+4<=data.count else {throw Issue("Truncated trajectory header or frame")}
        let v=data.withUnsafeBytes{$0.loadUnaligned(fromByteOffset:at,as:UInt32.self)}
        return big ? v.bigEndian:v.littleEndian
    }
    func num(_ at:Int) throws -> Int {Int(try word(at))}
    func indices(_ frames:Int,_ sites:Int) -> [Int] {
        // Keep both endpoints. Downsample the time axis only, never the molecules.
        let n=max(2,min(3000,4_000_000/max(1,sites)))
        if frames<=n {return Array(0..<frames)}
        return (0..<n).map{$0*(frames-1)/(n-1)}
    }
}

struct Track {
    let name:String,sites:Sites
    var frames=[[Position]](),numbers=[Int](),ps=[Float]()
    var samples=[Sample]()
    var radius:Float=0
    var sourceCount=0
    var links=[UInt8]()
    struct Sample {
        let contacts:Int,rg:Float
    }
    init(_ file:URL,_ topology:Sites? = nil, cancelled:()->Bool = {false}) throws {
        name=file.lastPathComponent
        switch file.pathExtension.lowercased() {
        case "pdb","ent":
            let pdb=try PDB(file)
            sites=pdb.sites;frames=pdb.models
            sourceCount=frames.count;numbers=Array(0..<sourceCount)
        case "xtc":
            let input=try Binary(file,big:true)
            let n=try input.num(4)
            guard (1...5_000_000).contains(n) else {throw Issue("Invalid XTC atom count")}
            try topology?.accepts(n)
            guard (topology?.indices.count ?? n)<=200_000 else {throw Issue("Over 200k sites. Add a matching PDB or select a subset.")}
            sites=topology ?? .cloud(n)
            var offsets=[Int](),pos=0
            while pos<input.data.count {
                guard try input.num(pos)==1995,try input.num(pos+4)==n,try input.num(pos+52)==n
                    else {throw Issue("Invalid XTC header or inconsistent atom count")}
                offsets.append(pos)
                if n<=9 {pos+=56+12*n}
                else {
                    let bytes=try input.num(pos+88)
                    guard bytes>0,bytes<=18*n+128 else {throw Issue("Bad XTC compressed block")}
                    pos+=92+((bytes+3)/4)*4
                }
                if cancelled(){throw Issue("Import cancelled")}
            }
            guard pos==input.data.count else {throw Issue("Truncated XTC frame")}
            sourceCount=offsets.count;numbers=input.indices(sourceCount,sites.indices.count)
            guard let stream=glowXTCOpen(file.path) else {throw Issue("Cannot open XTC")}
            defer {glowXTCClose(stream)}
            var buf=Array(repeating:Float(0),count:3*n)
            for i in numbers {
                if cancelled(){throw Issue("Import cancelled")}
                var time:Float=0
                guard glowXTCFrame(stream,Int64(offsets[i]),Int32(n),&buf,&time)==0,time.isFinite else {throw Issue("Bad XTC frame \(i+1)")}
                ps.append(time)
                frames.append(sites.indices.map{j in
                    let k=3*j
                    return Position(buf[k],buf[k+1],buf[k+2])*10
                })
            }
        case "dcd":
            var input=try Binary(file,big:false)
            if try input.num(0) != 84 {input.big=true}
            guard try input.num(0)==84,try input.num(88)==84,
                  String(decoding:input.data[4..<8],as:UTF8.self)=="CORD" else {throw Issue("Expected a 32-bit coordinate DCD")}
            let declared=try input.num(8),fixed=try input.num(40)
            let charmm=try input.num(84) != 0
            let box=try input.num(48) != 0 && charmm
            let fourth=try input.num(52) != 0 && charmm
            var pos=92
            func record(_ size:Int?=nil) throws -> Int {
                let len=try input.num(pos),start=pos+4
                guard size==nil || len==size,try input.num(start+len)==len else {throw Issue("Bad DCD record or truncated frame")}
                pos=start+len+4
                return start
            }
            _=try record()
            let n=try input.num(record(4))
            guard (1...5_000_000).contains(n),fixed<n else {throw Issue("Bad DCD atom count")}
            try topology?.accepts(n)
            guard (topology?.indices.count ?? n)<=200_000 else {throw Issue("Over 200k sites. Add a matching PDB or select a subset.")}
            sites=topology ?? .cloud(n)
            var map=[Int:Int]()
            if fixed>0 {
                let base=try record((n-fixed)*4)
                for i in 0..<(n-fixed) {
                    let id=try input.num(base+4*i)-1
                    guard id>=0,id<n,map[id]==nil else {throw Issue("Invalid DCD free atom index")}
                    map[id]=i
                }
            }
            var offsets=[(Int,Int,Int)]()
            while pos<input.data.count {
                if cancelled(){throw Issue("Import cancelled")}
                if box {_=try record()}
                let s=4*(offsets.isEmpty ? n:n-fixed)
                let a=try record(s),b=try record(s),c=try record(s)
                if fourth {_=try record(s)}
                offsets.append((a,b,c))
            }
            guard declared==0 || declared==offsets.count else {throw Issue("DCD frame count does not match header")}
            sourceCount=offsets.count;numbers=input.indices(sourceCount,sites.indices.count)
            for i in numbers {
                if cancelled(){throw Issue("Import cancelled")}
                let (a,b,c)=offsets[i]
                var row=[Position]();row.reserveCapacity(sites.indices.count)
                for (k,id) in sites.indices.enumerated() {
                    let j=i==0 || fixed==0 ? id : map[id] ?? -1
                    if j<0 {row.append(frames[0][k]);continue}
                    row.append(try Position(Float(bitPattern:input.word(a+j*4)),Float(bitPattern:input.word(b+j*4)),Float(bitPattern:input.word(c+j*4))))
                }
                frames.append(row)
            }
        default:throw Issue("Use PDB, XTC or DCD")
        }
        guard let first=frames.first,!first.isEmpty else {throw Issue("Empty trajectory")}
        guard first.count<=200_000 else {throw Issue("Over 200k sites. Add a PDB or select a subset.")}
        links=first.indices.map{i in
            if i==0 || !sites.trace || sites.chain[i] != sites.chain[i-1] {return 0}
            return simd_distance(first[i],first[i-1])<8.1 ? 1:0
        }
        for i in frames.indices {
            if cancelled(){throw Issue("Import cancelled")}
            let m=try Self.measure(&frames[i],sites)
            samples.append(m.0);radius=max(radius,m.1)
        }
    }

    // Coordinates are in Å. Rg uses equal site weights. Count unordered pairs
    // once, omitting up to three neighbours along each polymer.
    private static func measure(_ f:inout [Position],_ sites:Sites) throws -> (Sample,Float) {
        let centre=f.reduce(Position.zero,+)/Float(f.count)
        var sum=0.0,r2:Float=0,pairs=0
        var bins=[SIMD3<Int32>:[Int]]()
        for i in f.indices {
            f[i]-=centre
            let v=f[i],d=simd_length_squared(v)
            guard d.isFinite,d<1e16 else {throw Issue("Invalid coordinates")}
            sum+=Double(d);r2=max(r2,d)
            if !sites.trace {continue}
            let cell=SIMD3<Int32>(floor(v/8))
            for a:Int32 in -1...1 { for b:Int32 in -1...1 { for c:Int32 in -1...1 {
                guard let group=bins[cell &+ SIMD3<Int32>(a,b,c)] else {continue}
                for j in group where (i-j>3 || sites.chain[i] != sites.chain[j]) && simd_distance_squared(v,f[j])<=64 {pairs+=1}
            }}}
            bins[cell,default:[]].append(i)
        }
        return (Sample(contacts:pairs,rg:Float(sqrt(sum/Double(f.count)))/10),sqrt(r2))
    }
}
