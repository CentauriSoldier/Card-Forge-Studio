//! Headless material reference comparison. Files are test-owned raw mask/RGBA data.
use cfs_native::TextEffects::Mask;
fn main()->Result<(),Box<dyn std::error::Error>> {
    let args:Vec<String>=std::env::args().collect();
    if args.len()!=8 { return Err("Expected mask width height font-height neutral reference output".into()); }
    let alpha=std::fs::read(&args[1])?;
    let width=args[2].parse()?;let height=args[3].parse()?;let font_height=args[4].parse()?;
    let start=std::time::Instant::now();
    let mask=Mask::new(width,height,alpha,3.0,font_height)?;
    let output=mask.shade(args[5]=="true");
    let elapsed=start.elapsed();
    let reference=std::fs::read(&args[6])?;
    let mismatches=reference.iter().zip(output.as_raw()).filter(|(a,b)|a!=b).count();
    if reference.len()!=output.as_raw().len() || mismatches>0 { return Err(format!("{mismatches} differing bytes; reference {} output {}",reference.len(),output.as_raw().len()).into()); }
    output.save(&args[7])?;
    println!("Exact RGBA parity: {} pixels; native distance and shading {:.3} ms",width*height,elapsed.as_secs_f64()*1000.0);
    Ok(())
}
