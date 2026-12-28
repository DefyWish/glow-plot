import Foundation

// Vertices for one group, sampled in data coordinates. Censor marks follow
// the event at the same instant, with both included in the risk set.
struct Trace {
    let name:String
    var path:[Point]=[]
    var marks:[Point]=[]
}

func t95(_ df:Int) throws -> Double {
    let d=Double(df)
    var low=0.0,high=13.0
    for _ in 0..<45 {
        let t=(low+high)/2
        if try incBeta(d/(d+t*t),d/2,0.5)>0.05 {low=t} else {high=t}
    }
    return (low+high)/2
}

private func normalScore(_ p:Double)->Double {
    var l = -9.0,h=9.0
    for _ in 0..<44 {
        let z=(l+h)/2
        if 0.5*erfc(-z/sqrt(2.0))<p {l=z} else {h=z}
    }
    return (l+h)/2
}

private func kernel(_ v:[Double],_ sd:Double) throws -> [Point] {
    let iqr=quantile(v,0.75)-quantile(v,0.25)
    let bw=0.9*(iqr>0 ? min(iqr/1.34,sd) : sd)*pow(Double(v.count),-0.2)
    let lo=v.first!-3*bw,hi=v.last!+3*bw
    guard bw.isNormal, (hi-lo).isNormal, hi>lo else {throw Issue("Density needs variation. Try plot strip *")}
    // Keep several samples per bandwidth, even with isolated outliers.
    let span=(hi-lo)/bw
    guard span<=1024 else {throw Issue("Extreme range for density. Try plot strip *")}
    let n=max(160,Int(ceil(5*span)))
    let factor=1/(sqrt(2*Double.pi)*bw*Double(v.count))
    return (0...n).map {j in
        let x=lo+(hi-lo)*(Double(j)/Double(n))
        var total=0.0
        for z in v {
            let u=(x-z)/bw
            if abs(u)<9 {total+=exp(-0.5*u*u)}
        }
        return (x,total*factor)
    }
}

extension Graph {
    mutating func prepareStatistics(_ kind:Kind,_ b:Book) throws {
        let c=b.selected,t=b.table,total=t.rows.count
        func id(_ i:Int)->String { t.firstIsID ? t.rows[i][0] : "#\(i+1)" }
        func xLabel(_ i:Int)->String { t.names[c[i]] }
        func pairedRows() throws -> [(Int,[Double])] {
            let valid=t.rows.enumerated().compactMap { j,r -> (Int,[Double])? in
                let values=c.compactMap{val(r[$0])}
                return values.count==c.count ? (j,values):nil
            }
            if valid.isEmpty {throw Issue("No complete rows")}
            return valid
        }
        var minX=Double.infinity,maxX = -Double.infinity
        var minY=Double.infinity,maxY = -Double.infinity
        func span(_ x:Double,_ y:Double) {
            minX=min(minX,x);maxX=max(maxX,x)
            minY=min(minY,y);maxY=max(maxY,y)
        }
        switch kind {
        case .violin,.mean,.strip,.density,.ecdf:
            let lines=kind == .density || kind == .ecdf
            let limit=lines ? 4:10
            guard c.count<=limit else {throw Issue("Select up to \(limit) groups")}
            xlabel=lines ? (c.count==1 ? xLabel(0):"Value"):"Group"
            ylabel=lines ? (kind == .ecdf ? "Fraction":"Density"):"Value"
            if kind == .mean {
                switch b.errorBar ?? .sd {
                case .sd:mode="MEAN +/- SD"
                case .sem:mode="MEAN +/- SEM"
                case .ci:mode="MEAN / 95% CI"
                }
            }
            for (j,col) in c.enumerated() {
                let name=t.names[col],u=Double(j+1)
                let raw=t.rows.enumerated().compactMap { k,r -> (Int,Double)? in
                    guard let z=val(r[col]) else {return nil}
                    return (k,z)
                }
                let v=raw.map{$0.1}.sorted()
                guard let l=v.first,let h=v.last else {throw Issue("No numbers in "+name)}
                let s=Summary(v)
                guard s.ss.isFinite,s.mean.isFinite else {throw Issue("Rescale "+name)}
                skipped+=total-v.count
                if !lines {labels.append(name)}
                switch kind {
                case .mean:
                    guard v.count>=2 else {throw Issue("Need 2+ numbers per group")}
                    let se=s.sd/sqrt(Double(s.n)),d:Double
                    switch b.errorBar ?? .sd {
                    case .sd:d=s.sd
                    case .sem:d=se
                    case .ci:d=try t95(s.n-1)*se
                    }
                    span(u,s.mean-d);span(u,s.mean+d)
                    points.append((u,s.mean));tags.append(name)
                    intervals.append((s.mean-d,s.mean+d))
                    readings.append("\(name)  n=\(s.n)   mean \(fmt(s.mean,7))   +/- \(fmt(d,7))")
                case .strip:
                    span(u,l);span(u,h)
                    guard v.count<=10000 else {throw Issue("Strip: up to 10000 points per group")}
                    for (k,item) in raw.enumerated() {
                        let f=(Double(k)*0.61803398875).truncatingRemainder(dividingBy:1)
                        let jitter=k==0 ? 0:(f-0.5)*0.47
                        points.append((u+jitter,item.1))
                        readings.append("\(name)    \(id(item.0))    Y = \(fmt(item.1,9))")
                    }
                    intervals.append((s.mean,Double(s.n)))
                    mode="STRIP / MEAN"
                case .violin,.density:
                    guard v.count>=2,v.count<=20000 else {throw Issue("Density: 2 to 20000 values per group")}
                    let curve=try kernel(v,s.sd)
                    if kind == .violin {
                        let peak=curve.map{$0.1}.max()!
                        guard peak.isNormal else {throw Issue("Rescale "+name)}
                        traces.append(Trace(name:name,path:curve.map{($0.0,$0.1/peak)}))
                        let med=quantile(v,0.5),q1=quantile(v,0.25),q3=quantile(v,0.75)
                        span(u,curve.first!.0);span(u,curve.last!.0)
                        intervals.append((q1,q3));points.append((u,med))
                        readings.append("\(name)   n=\(s.n)  Q1 \(fmt(q1))  Med \(fmt(med))  Q3 \(fmt(q3))")
                    } else {
                        traces.append(Trace(name:name,path:curve))
                        for p in curve {
                            span(p.0,p.1);points.append(p);tags.append(name)
                        }
                        minY=0
                    }
                case .ecdf:
                    var trace=Trace(name:name,path:[(l,0)])
                    var k=0
                    while k<v.count {
                        let z=v[k]
                        trace.path.append((z,Double(k)/Double(v.count)))
                        repeat { k+=1 } while k<v.count && v[k]==z
                        let y=Double(k)/Double(v.count)
                        trace.path.append((z,y));points.append((z,y));tags.append(name)
                    }
                    traces.append(trace);span(l,0);span(h,1)
                default:break
                }
            }
        case .paired:
            guard (2...8).contains(c.count) else {throw Issue("Paired: select 2 to 8 columns")}
            let rows=try pairedRows()
            guard rows.count<=500 else {throw Issue("Paired: limit 500 complete rows")}
            labels=c.map{t.names[$0]};skipped=total-rows.count
            mode="PAIRED  N=\(rows.count)";xlabel="Condition";ylabel="Value"
            for (k,v) in rows {
                let line=v.enumerated().map{(Double($0.offset+1),$0.element)}
                traces.append(Trace(name:id(k),path:line))
                for (j,p) in line.enumerated() {
                    span(p.0,p.1);points.append(p)
                    readings.append("\(id(k))    \(labels[j])    Y = \(fmt(p.1,9))")
                }
            }
        case .qq:
            guard c.count==1 else {throw Issue("Normal Q-Q: select one column")}
            let raw=t.rows.enumerated().compactMap{ k,r -> (Int,Double)? in
                guard let y=val(r[c[0]]) else {return nil};return (k,y)
            }.sorted{$0.1<$1.1}
            let n=raw.count
            guard n>=3 else {throw Issue("Q-Q: need 3+ observations")}
            let sorted=raw.map{$0.1},l=quantile(sorted,0.25),h=quantile(sorted,0.75)
            references=[(h-l)/(2*normalScore(0.75)),l/2+h/2]
            for (i,item) in raw.enumerated() {
                let z=normalScore((Double(i)+0.5)/Double(n))
                points.append((z,item.1));tags.append(id(item.0));span(z,item.1)
            }
            skipped=total-n;mode="NORMAL Q-Q";xlabel="Normal quantile";ylabel=xLabel(0)
        case .residual,.bland:
            guard c.count==2 else {throw Issue("Select two paired columns")}
            let data=try pairedRows(),pairs=data.map{($0.1[0],$0.1[1])}
            skipped=total-data.count;tags=data.map{id($0.0)}
            if kind == .residual {
                guard pairs.count>2 else {throw Issue("Residual: need at least 3 pairs")}
                let reg=try Regression(pairs)
                points=pairs.map{p in let fit=p.0*reg.slope+reg.intercept;return (fit,p.1-fit)}
                mode="OLS RESIDUALS";xlabel="Fitted "+xLabel(1);ylabel="Observed - fitted"
                references=[0];minY=0;maxY=0
            } else {
                guard pairs.count>=2 else {throw Issue("Need 2+ pairs")}
                points=pairs.map{($0.0/2+$0.1/2,$0.0-$0.1)}
                let s=Summary(points.map{$0.1})
                references=[s.mean,s.mean-1.96*s.sd,s.mean+1.96*s.sd]
                minY=references[1];maxY=references[2]
                mode="BLAND-ALTMAN";xlabel="Pair mean";ylabel=xLabel(0)+" - "+xLabel(1)
            }
            for p in points {span(p.0,p.1)}
        case .corr:
            guard (2...14).contains(c.count) else {throw Issue("Pearson: select 2 to 14 variables")}
            let data=try pairedRows()
            guard data.count>=3 else {throw Issue("Need 3+ complete rows")}
            skipped=total-data.count
            let cols=c.indices.map{j in data.map{$0.1[j]}}
            let stats=cols.map(Summary.init)
            guard stats.allSatisfy({$0.ss.isFinite && $0.ss>0}) else {throw Issue("Constant column or overflow")}
            labels=c.map{t.names[$0]};mode="PEARSON  N=\(data.count)"
            for i in c.indices {
                var row=[Double?]()
                for j in c.indices {
                    var r=0.0
                    for k in data.indices {
                        r+=(cols[i][k]-stats[i].mean)*(cols[j][k]-stats[j].mean)
                    }
                    r=max(-1,min(1,r/sqrt(stats[i].ss)/sqrt(stats[j].ss)))
                    row.append(r)
                    if j<i {
                        points.append((Double(j),Double(i)))
                        readings.append("\(labels[i]) / \(labels[j])   r = \(fmt(r,8))   n = \(data.count)")
                    }
                }
                heat.append(row)
            }
            span(0,-1);span(Double(c.count),1)
        case .forest:
            guard c.count==3 else {throw Issue("Forest: select estimate, lower, upper")}
            let rows=try pairedRows()
            guard rows.count<=14 else {throw Issue("Forest: limit 14 intervals")}
            skipped=total-rows.count
            let ref=b.reference ?? 0
            references=[ref];span(ref,0)
            for (j,p) in rows {
                guard p[1]<=p[0],p[0]<=p[2] else {throw Issue("Check lower <= estimate <= upper: "+id(j))}
                intervals.append((p[1],p[2]));labels.append(id(j))
                points.append((p[0],Double(points.count+1)))
                readings.append("\(id(j))  \(fmt(p[0],7))   [\(fmt(p[1],7)), \(fmt(p[2],7))]")
                span(p[1],0);span(p[2],1)
            }
            xlabel=xLabel(0);mode="FOREST / INTERVAL"
        case .km:
            guard c.count==2 || c.count==3 else {throw Issue("KM: time, event 1/0, optional group")}
            var groups=[String:[(Double,Int)]]()
            for (j,row) in t.rows.enumerated() {
                let key=c.count==3 ? row[c[2]].trimmingCharacters(in:.whitespaces) : "All"
                guard !key.isEmpty,let time=val(row[c[0]]),let event=val(row[c[1]]) else {skipped+=1;continue}
                guard time>=0,event==0 || event==1 else {throw Issue("KM: time >= 0 and event 0/1 at row \(j+1)")}
                groups[key,default:[]].append((time,Int(event)))
                if groups.count>4 {throw Issue("KM: limit 4 groups")}
            }
            span(0,1)
            for key in groups.keys.sorted() {
                let data=groups[key]!.sorted{$0.0<$1.0}
                var trace=Trace(name:key,path:[(0,1)])
                var k=0,survival=1.0
                while k<data.count {
                    let time=data[k].0,risk=data.count-k,start=k
                    var events=0
                    repeat {events+=data[k].1;k+=1} while k<data.count && data[k].0==time
                    trace.path.append((time,survival))
                    survival*=Double(risk-events)/Double(risk)
                    trace.path.append((time,survival))
                    let censored=k-start-events
                    if censored>0 {trace.marks.append((time,survival))}
                    points.append((time,survival));span(time,0)
                    readings.append("\(key) t=\(fmt(time))  S=\(fmt(survival))  risk=\(risk)  d=\(events)  c=\(censored)")
                }
                traces.append(trace)
            }
            guard !traces.isEmpty else {throw Issue("KM: no complete rows")}
            if maxX==0 {maxX=1}
            mode="KAPLAN-MEIER";xlabel=xLabel(0);ylabel="Survival"
        default:throw Issue("Unknown plot")
        }
        guard [minX,minY,maxX,maxY].allSatisfy(\.isFinite) else {throw Issue("Rescale input data")}
        if kind.groupedAxis {minX=0.5;maxX=Double(labels.count)+0.5}
        xs=try Scale(minX,maxX,kind.groupedAxis ? [minX,maxX]:b.xrange)
        if (kind == .ecdf || kind == .km) && b.yrange == nil {
            ys=try Scale(0,1,[0,1])
            ys.ticks=(0...5).map{Double($0)/5}
        } else {ys=try Scale(minY,maxY,b.yrange)}
    }
}
