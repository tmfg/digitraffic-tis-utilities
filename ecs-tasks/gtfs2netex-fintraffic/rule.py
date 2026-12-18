import sh
import logging
import os
import fnmatch

logger = logging.getLogger()
env = os.environ.copy()  # copy existing env
env["TMPDIR"] = "/app/tmp"

def run(job, input_dir, output_dir):
    try:
        logger.info(f"Rule run for publicID {str(job["entry"]["publicId"])}")
        # Added 8hours timeout
        sh.node("--expose-gc", "--max-old-space-size=20480", "build/netex/converter.js",
               "--gtfs", os.path.realpath(os.path.join(input_dir, "gtfs.zip")),
               "--netex", os.path.realpath(output_dir),
               _out=os.path.join(output_dir, "stdout.log"),
               _err=os.path.join(output_dir, "stderr.log"),
               _env=env  # Node will use this
        )
        logger.info(f"Rule converter completed for publicID {str(job["entry"]["publicId"])}")
        # add all route XMLs as result
        routes = dict.fromkeys(fnmatch.filter(os.listdir(output_dir), '*_line_*.xml'), ['result'])
        stops = dict.fromkeys(fnmatch.filter(os.listdir(output_dir), '*_all_stops.xml'), ['stops'])
        stats = dict.fromkeys(fnmatch.filter(os.listdir(output_dir), '*_stats.xml'), ['stats'])
        defaults = {
            'stdout.log': ['debug'],
            'stderr.log': ['debug'],
            'report.json': ['report'],
            'report.html': ['report'],
            'errors.json': ['debug']
        }
        return {**routes, **stops, **stats, **defaults}
    except sh.ErrorReturnCode as e:
        logger.warning(f"Failed rule run for publicID {str(job["entry"]["publicId"])}")
        logger.exception("failed to run subprocess")
        return dict()
    except sh.TimeoutException as e:
        logger.warning(f"Timeout while running rule for publicID {str(job["entry"]["publicId"])} :> {str(e)}")
        logger.exception("npm convert subprocess timed out")
        return dict()
    except Exception as e:
        logger.warning(f"Unexpected error for publicID {str(job["entry"]["publicId"])} : > {str(e)}")
        return dict()
