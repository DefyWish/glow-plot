import Foundation

// y = low + (high - low) / (1 + (mid / x)^hill).
// For fixed midpoint and exponent the two plateaus are linear parameters.
// Search the remaining two log-parameters with a shrinking local mesh.
struct Logistic {
    let low,high,mid,hill,r2:Double
    func value(_ x:Double) -> Double {
        x<=0 ? low : low+(high-low)/(1+exp((log(mid)-log(x))*hill))
    }
    init(_ pairs:[Point]) throws {
        guard (5...4096).contains(pairs.count),pairs.allSatisfy({$0.0>=0}),
              Set(pairs.map{$0.0}).count>=5 else { throw Issue("4PL: 5 distinct nonnegative X; max 4096 rows") }
        let data=pairs.map{($0.0==0 ? -Double.infinity:log($0.0),$0.1)}
        let y=Summary(data.map{$0.1})
        let logs=data.map{$0.0}.filter(\.isFinite)
        let l=logs.min()!,h=logs.max()!
        guard h-l>1e-6,h-l<90,y.ss>0,y.ss.isFinite else {throw Issue("4PL: check X range and Y variance")}
        var best=Double.infinity,u=0.0,v=0.0,a=0.0,b=0.0
        func probe(_ center:Double,_ shape:Double) {
            if center<l-4 || center>h+4 || abs(shape)>4 {return}
            let power=exp(shape)
            var mx=0.0,mxy=0.0,sx=0.0
            for (x,z) in data {
                let t=1/(1+exp((center-x)*power))
                mx+=t;sx+=t*t;mxy+=t*(z-y.mean)
            }
            let den=sx-mx*mx/Double(data.count)
            if den<1e-10 {return}
            let slope=mxy/den,base=y.mean-slope*mx/Double(data.count)
            var loss=0.0
            for (x,z) in data {
                let residual=base+slope/(1+exp((center-x)*power))-z
                loss+=residual*residual
            }
            if loss<best {best=loss;u=center;v=shape;a=base;b=base+slope}
        }
        for i in 0...14 {
            for shape in [-1.6,-0.8,0.0,0.65,1.3,2.2] {probe(l+(h-l)*Double(i)/14,shape)}
        }
        var du=min(2,max(0.08,(h-l)/12)),dv=0.5
        for _ in 0..<160 {
            let u0=u,v0=v
            for i in -1...1 {for j in -1...1 where i != 0 || j != 0 {probe(u0+du*Double(i),v0+dv*Double(j))}}
            if u0==u && v0==v {du*=0.5;dv*=0.5}
            if max(du,dv)<1e-8 {break}
        }
        guard best.isFinite,best<y.ss,abs(v)<3.99,u>l-3.99,u<h+3.99,exp(u)>0,exp(u).isFinite,
              max(du,dv)<1e-5 else {throw Issue("4PL unstable. Check range and plateaus")}
        low=a;high=b;mid=exp(u);hill=exp(v);r2=1-best/y.ss
    }
}
extension Graph {
    func predict(_ v:Double,inverse:Bool) throws -> String {
        let x:Double,y:Double
        if let f=fit {
            x=inverse ? (v-f.intercept)/f.slope:v
            y=inverse ? v:f.slope*x+f.intercept
        } else if let f=logistic {
            if inverse {
                let ratio=(v-f.low)/(f.high-v)
                guard ratio>=0 else {throw Issue("Y outside fitted plateaus")}
                x=f.mid*pow(ratio,1/f.hill);y=v
            } else {
                guard v>=0 else {throw Issue("4PL needs X >= 0")}
                x=v;y=f.value(v)
            }
        } else {throw Issue("Fit a curve first")}
        guard x.isFinite,y.isFinite else {throw Issue("No finite solution")}
        let input=points.map{$0.0}
        let extra=x<input.min()! || x>input.max()!
        return "X = \(fmt(x,8))     Y = \(fmt(y,8))"+(extra ? "   OUTSIDE X RANGE":"")
    }
    func parameters() throws -> [String] {
        var out=[mode,"N = \(points.count)    skipped = \(skipped)",""]
        if let f=fit {
            out+=["y = m*x + b","Slope       "+fmt(f.slope,10),"Intercept   "+fmt(f.intercept,10),"R²          "+fmt(f.r2,10)]
        } else if let f=logistic {
            out+=["y = A + (D-A)/(1+(C/x)^B)","A   y(0)    "+fmt(f.low,9),"D   y(inf)  "+fmt(f.high,9),"C   x50     "+fmt(f.mid,9),"B   Hill    "+fmt(f.hill,9),"R²          "+fmt(f.r2,9)]
        } else {throw Issue("Use fit linear / fit 4pl")}
        return out+["","predict <x>    /    inverse <y>"]
    }
}
