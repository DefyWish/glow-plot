import Foundation
import Accelerate

struct Summary {
    var n=0, mean=0.0, ss=0.0
    var sd:Double { n>1 ? sqrt(max(0, ss/Double(n-1))) : .nan }
    init(_ x:[Double]) {
        for a in x {
            n+=1
            let d=a-mean
            mean+=d/Double(n)
            ss+=d*(a-mean)
        }
    }
}
func quantile(_ sorted:[Double], _ p:Double) -> Double {
    let t=Double(sorted.count-1)*p, i=Int(t)
    return sorted[i]+(t-Double(i))*(sorted[min(i+1,sorted.count-1)]-sorted[i])
}
struct Regression {
    let slope, intercept, r2, r:Double
    init(_ xy:[(Double,Double)]) throws {
        let a=Summary(xy.map{$0.0}), b=Summary(xy.map{$0.1})
        guard a.n>1 && a.ss>0 && a.ss.isFinite && b.ss.isFinite else { throw Issue("Need 2+ pairs and varying X") }
        let cov=xy.reduce(0.0){$0+($1.0-a.mean)*($1.1-b.mean)}
        slope=cov/a.ss
        intercept=b.mean-slope*a.mean
        guard slope.isFinite && intercept.isFinite else {throw Issue("Scale out of range")}
        r=b.ss>0 ? max(-1,min(1,cov/sqrt(a.ss)/sqrt(b.ss))) : .nan
        r2=r*r
    }
}
// Regularized incomplete beta, continued fraction evaluated by modified Lentz.
func incBeta(_ x:Double,_ a:Double,_ b:Double) throws -> Double {
    if x<=0 {return 0}; if x>=1 {return 1}
    guard x.isFinite, a>0,b>0 else {throw Issue("Undefined tail probability")}
    if x>(a+1)/(a+b+2) {return try 1-incBeta(1-x,b,a)}
    func clamp(_ y:Double)->Double {abs(y)<1e-280 ? 1e-280 : y}
    var c=1.0, d=1/clamp(1-(a+b)*x/(a+1)), h=d
    for i in 1...1000 {
        let m=Double(i),u=a+2*m
        let f=m*(b-m)*x/((u-1)*u)
        d=1/clamp(1+f*d);c=clamp(1+f/c);h*=d*c
        let g = -(a+m)*(a+b+m)*x/(u*(u+1))
        d=1/clamp(1+g*d);c=clamp(1+g/c);h*=d*c
        if abs(d*c-1)<1e-13 {
            let z=lgamma(a+b)-lgamma(a)-lgamma(b)+a*log(x)+b*log1p(-x)
            return max(0,min(1,exp(z)*h/a))
        }
    }
    throw Issue("Beta fraction did not converge")
}
struct TestResult {
    var statistic,df,p:Double
    var n:Int
}
func ttest(_ t:Table,_ cols:[Int],paired:Bool) throws -> TestResult {
    guard cols.count==2 else {throw Issue("Select two columns")}
    let m:Double,se2:Double,df:Double,n:Int
    if paired {
        let d=Summary(t.pairs(cols[0],cols[1]).map{$0.0-$0.1})
        n=d.n; m=d.mean;se2=d.sd*d.sd/Double(n);df=Double(n-1)
    } else {
        let a=Summary(t.vector(cols[0])),b=Summary(t.vector(cols[1]))
        let u=a.sd*a.sd/Double(a.n),v=b.sd*b.sd/Double(b.n)
        m=a.mean-b.mean;se2=u+v;n=a.n+b.n
        df=se2*se2/(u*u/Double(a.n-1)+v*v/Double(b.n-1))
    }
    guard se2>0,se2.isFinite,df>0,df.isFinite else {throw Issue("Need 2+ observations and nonzero SE")}
    let z=m/sqrt(se2)
    return try TestResult(statistic:z,df:df,p:incBeta(df/(df+z*z),df/2,0.5),n:n)
}
func anova(_ t:Table,_ cols:[Int]) throws -> TestResult {
    let gs=cols.map{Summary(t.vector($0))},k=Double(gs.count-1)
    let n=gs.reduce(0){$0+$1.n},df=Double(n-gs.count)
    let mean=gs.reduce(0.0){$0+Double($1.n)*$1.mean}/Double(n)
    let between=gs.reduce(0.0){$0+Double($1.n)*pow($1.mean-mean,2)}
    let within=gs.reduce(0.0){$0+$1.ss}
    guard k>0,gs.allSatisfy({$0.n>1}),within>0 else {throw Issue("Need 2+ groups with replicates and variance")}
    let f=between/k/(within/df)
    return try TestResult(statistic:f,df:df,p:incBeta(df/(df+k*f),df/2,k/2),n:n)
}
// Center each feature; rows are observations. Vectors returned in column-major order.
func pca(_ t:Table,_ cols:[Int]) throws -> ([(Double,Double)],[Double]) {
    guard (2...128).contains(cols.count) else {throw Issue("PCA: select 2 to 128 variables")}
    let rows=t.rows.map{ r in cols.compactMap{val(r[$0])} }.filter{$0.count==cols.count}
    guard rows.count>=3 else {throw Issue("PCA needs 3+ complete rows")}
    let n=rows.count,m=cols.count
    var x=[Double]();x.reserveCapacity(n*m)
    for j in 0..<m {
        let y=rows.map{$0[j]}, avg=Summary(y).mean
        x.append(contentsOf:y.map{$0-avg})
    }
    var gram=[Double](repeating:0,count:m*m)
    x.withUnsafeBufferPointer { ptr in
        cblas_dgemm(CblasColMajor,CblasTrans,CblasNoTrans,Int32(m),Int32(m),Int32(n),1,ptr.baseAddress!,Int32(n),ptr.baseAddress!,Int32(n),0,&gram,Int32(m))
    }
    guard gram.allSatisfy(\.isFinite) else {throw Issue("PCA: rescale values")}
    var size=Int32(m),ld=size,work=[Double](repeating:0,count:4*m),l=Int32(work.count)
    var job:Int8=86,tri:Int8=85,eig=[Double](repeating:0,count:m),info:Int32=0
    dsyev_(&job,&tri,&size,&gram,&ld,&eig,&work,&l,&info)
    let total=eig.reduce(0,+)
    guard info==0,total>0 && total.isFinite else {throw Issue("PCA: no variance or solver failed")}
    func score(_ i:Int,_ k:Int) -> Double {
        var z=0.0
        for j in 0..<m { z+=x[j*n+i]*gram[k*m+j] }
        return z
    }
    return ((0..<n).map{ (score($0,m-1),score($0,m-2)) },eig.reversed().map{max(0,$0)/total*100})
}
func statistics(_ b:Book,_ op:String) throws -> [String] {
    let t=b.table,c=b.selected
    guard !c.isEmpty else {throw Issue("Select columns with SPACE")}
    var out = [op.uppercased()+"   /   "+c.map{t.id($0)}.joined(separator:" ")]
    switch op {
    case "stats":
        for i in c {
            let a=t.vector(i).sorted(),s=Summary(a)
            out += ["",t.id(i)+"   "+t.names[i],"N \(s.n)    SKIPPED \(t.rows.count-s.n)"]
            if !a.isEmpty {
                out += ["Mean  \(fmt(s.mean,7))     SD  \(fmt(s.sd,7))","Min   \(fmt(a.first!))    Max  \(fmt(a.last!))","Q1    \(fmt(quantile(a,0.25)))    Median  \(fmt(quantile(a,0.5)))    Q3  \(fmt(quantile(a,0.75)))"]
            }
        }
    case "welch","paired","anova":
        let a=op=="anova"
        let z=try a ? anova(t,c) : ttest(t,c,paired:op=="paired")
        out += ["", a ? "One-way ANOVA" : (op=="paired" ? "Paired t test  /  two-sided" : "Welch t test  /  two-sided"),
                "N     \(z.n)",(a ? "F" : "t")+"     \(fmt(z.statistic,8))","df    "+(a ? "\(c.count-1), " : "")+fmt(z.df,8),"p     "+fmt(z.p,8)]
        out += ["", op=="paired" ? "Complete pairs only" : "Finite values per group"]
        for i in c {let s=Summary(t.vector(i));out.append("\(t.id(i))    n=\(s.n)    missing=\(t.rows.count-s.n)")}
    case "corr":
        guard c.count==2 else {throw Issue("Select X and Y")}
        let pairs=t.pairs(c[0],c[1]),r=try Regression(pairs).r,df=Double(pairs.count-2)
        guard r.isFinite,df>0 else {throw Issue("Need 3+ pairs with variation")}
        let p=try incBeta(1-r*r,df/2,0.5)
        out+=["","Pearson correlation / two-sided","Pairs  \(pairs.count)    Skipped  \(t.rows.count-pairs.count)","r      \(fmt(r,8))","p      \(fmt(p,8))"]
    default:throw Issue("Unknown test")
    }
    return out
}
